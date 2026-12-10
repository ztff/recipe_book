import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/cook_notify.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/cook/cook_mode_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.115：到点提醒的两条修复，各自钉一个回归。
///
/// 背景：这两条都不是「写了新功能」，而是**功能一直在、但从来不生效**——
/// 1. 「计时到点响提示音」这个开关从上线起在 Android 上就是空的：代码调
///    `SystemSound.play(SystemSoundType.alert)`，而 Flutter 的注释写得很清楚，
///    这个类型只有桌面端支持，Android / iOS 直接忽略。实机验证到点一声不响。
/// 2. 后台到点晚了一分多钟：排的是精确闹钟，但 `SCHEDULE_EXACT_ALARM` 默认
///    没授予，代码静默回退到 `setAndAllowWhileIdle`，被系统攒着批量发。
///
/// 两条的共同点：`flutter test` 跑在桌面 VM 上，原生侧一条代码都走不到，
/// 所以测试全绿、真机上却是坏的。这里补两道网：
/// - 用 [CookTimerNotify.debugCallLog] 把「该调原生的时候到底调没调」记下来；
/// - 用文本断言钉住 Android 侧那几行接线（清单权限、通道分支、铃声实现），
///   谁把它们删了，测试就红。
void main() {
  /// 做菜页进来就开屏幕常亮（走 wakelock_plus 的 pigeon 通道）。测试环境没有
  /// 原生侧，那边是直接抛 PlatformException 的，不是静默返回 null —— 不挡掉
  /// 整个页面都 pump 不起来。
  const wakelock =
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle';

  setUpAll(() async {
    app.appDb = AppDb.memory();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
      wakelock,
      (ByteData? message) async =>
          const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(wakelock, null);
  });

  tearDown(() {
    CookTimerNotify.debugCallLog = null;
    appSettings.value = const AppSettings();
  });

  group('原生调用契约', () {
    setUp(() {
      CookTimerNotify.debugCallLog = <String>[];
    });

    test('到点响铃发的是 sound，不是被忽略的 SystemSound', () async {
      await CookTimerNotify.playSound();
      expect(CookTimerNotify.debugCallLog, ['sound']);
    });

    test('排后台闹钟把秒数和标题正文一起交给原生', () async {
      await CookTimerNotify.schedule(
        id: 2,
        seconds: 90,
        title: '第 3 步时间到',
        body: '冷油下葱白',
      );
      expect(
        CookTimerNotify.debugCallLog,
        ['schedule id=2 seconds=90 silent=false'],
      );
    });

    test('静音渠道要把 silent 传下去', () async {
      await CookTimerNotify.schedule(
        id: 0,
        seconds: 30,
        title: 't',
        body: 'b',
        silent: true,
      );
      expect(CookTimerNotify.debugCallLog, ['schedule id=0 seconds=30 silent=true']);
    });

    test('秒数非正数不排闹钟（防止立刻炸一个通知）', () async {
      await CookTimerNotify.schedule(id: 1, seconds: 0, title: 't', body: 'b');
      await CookTimerNotify.schedule(id: 1, seconds: -3, title: 't', body: 'b');
      expect(CookTimerNotify.debugCallLog, isEmpty);
    });

    test('单个撤销和全撤分开走，退出页面走全撤', () async {
      await CookTimerNotify.cancel(3);
      await CookTimerNotify.cancelAll();
      expect(CookTimerNotify.debugCallLog, ['cancel id=3', 'cancelAll']);
    });

    test('通知权限只在真机上申请，日志里也该有它', () async {
      await CookTimerNotify.ensurePermission();
      expect(CookTimerNotify.debugCallLog, ['ensurePermission']);
    });
  });

  group('做菜页到点', () {
    RecipeDetail detail() {
      final db = AppDb.memory();
      final id = db.saveRecipe(
        RecipeDraft(
          name: '葱油拌面',
          ingredients: [DraftIngredient(name: '面', qty: 200, unit: '克')],
          steps: [DraftStep(text: '煮面到八分熟', timerSeconds: 1)],
        ),
        'congyoubanmian',
      );
      return db.detail(id)!;
    }

    /// 点开始计时 → 真等 1.3 秒（页面用的是真实时钟）→ 推 ticker 到点。
    Future<void> runToDone(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(home: CookModePage(detail: detail())));
      await tester.pump();
      await tester.tap(find.textContaining('开始计时'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1300)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
    }

    testWidgets('开着响提示音：到点必须调原生响铃', (tester) async {
      CookTimerNotify.debugCallLog = <String>[];
      await runToDone(tester);
      expect(
        CookTimerNotify.debugCallLog,
        contains('sound'),
        reason: '设置里「计时到点响提示音」是开的，到点却没喊原生——'
            '这正是 1.9.115 修的 bug（SystemSound.alert 在 Android 上被忽略）',
      );
    });

    testWidgets('关掉响提示音：到点一声不响，别偷着响', (tester) async {
      appSettings.value =
          const AppSettings().copyWith(timerSound: false, timerVibrate: false);
      CookTimerNotify.debugCallLog = <String>[];
      await runToDone(tester);
      expect(CookTimerNotify.debugCallLog, isNot(contains('sound')));
    });

    testWidgets('到点还是会弹提示条，改响铃没把提示弄丢', (tester) async {
      CookTimerNotify.debugCallLog = <String>[];
      await runToDone(tester);
      expect(find.textContaining('步的时间到了'), findsOneWidget);
    });
  });

  group('Android 侧接线不许被拆', () {
    String read(String path) => File(path).readAsStringSync();

    test('清单里有精确闹钟权限（两条都要，新老系统各用一条）', () {
      final manifest = read('android/app/src/main/AndroidManifest.xml');
      expect(
        manifest.contains('android.permission.USE_EXACT_ALARM'),
        isTrue,
        reason: '缺了它，Android 13+ 的精确闹钟照旧要用户手动授权，'
            '后台到点又会晚一分多钟',
      );
      expect(
        manifest.contains('android.permission.SCHEDULE_EXACT_ALARM'),
        isTrue,
        reason: '旧系统（Android 12 及以下）只认这一条',
      );
      expect(manifest.contains('android.permission.POST_NOTIFICATIONS'), isTrue,
          reason: '没有通知权限，后台到点连通知都弹不出来');
    });

    test('计时通道里 sound 分支接上了原生响铃', () {
      final activity =
          read('android/app/src/main/kotlin/com/yg/recipe_book/MainActivity.kt');
      expect(
        activity.contains('"sound"') && activity.contains('TimerAlarm.playSound'),
        isTrue,
        reason: 'Dart 侧 playSound() 走的就是这个分支，删了就又回到一声不响',
      );
    });

    test('铃声实现用的是闹铃声道，并且到时间自己停', () {
      final alarm =
          read('android/app/src/main/kotlin/com/yg/recipe_book/TimerAlarm.kt');
      expect(alarm.contains('fun playSound'), isTrue);
      expect(
        alarm.contains('USAGE_ALARM'),
        isTrue,
        reason: '走闹铃声道才不会跟着媒体音量静音，勿扰下也能响',
      );
      expect(
        alarm.contains('2500'),
        isTrue,
        reason: '2.5 秒后自动停，不能一直响到用户来关',
      );
    });

    test('Dart 侧到点调的是原生响铃，没有退回 SystemSound', () {
      final page = read('lib/features/cook/cook_mode_page.dart');
      expect(page.contains('CookTimerNotify.playSound()'), isTrue);
      expect(
        page.contains('SystemSound.play'),
        isFalse,
        reason: 'SystemSound.alert 在 Android / iOS 上是空操作（Flutter 源码注释'
            '写明的），别再调它来"响提示音"',
      );
    });

    test('Android 分支不能被 _supported 挡掉', () {
      final notify = read('lib/core/cook_notify.dart');
      expect(notify.contains('Platform.isAndroid'), isTrue);
      expect(
        notify.contains("invokeMethod<void>('sound')"),
        isTrue,
        reason: '原生响铃的唯一入口就是 yg/timer 的 sound 方法',
      );
    });
  });
}
