import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/cook_settings_page.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_surfaces.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 1.9.78：设置子页两处"同一件事两套写法"。
///
/// 1. 烹饪模式：四行开关挨在一张卡里、行间一根线都没有（外观、数据、识别那几页
///    都有），读起来是一片浮着的文字；最后一行说明写着「…也能提醒（Android）」，
///    135% 下折成两行，M3E 把左侧铃铛垂直居中到第二行旁边，像个项目符号
///    （1.9.75 在调序页踩过同样的坑）。
/// 2. 数据与备份：行标题写「备份到 Download」，卡片下面那句写
///    「下载/recipe_book_backup 有 1 份」——同一屏里同一个目录两种叫法。
///
/// ⚠️ 规格变更（批一 U08）：第二行「计时到点响提示音」原来没有说明，四行里
/// 它最短一截。批一给它补了「跟系统闹钟音量」（照 TimerAlarm.playSound 的实现
/// 写的：走 TYPE_ALARM / USAGE_ALARM，响的是闹钟音轨）。下面那张表里那一行
/// 的 subtitle 从 `null` 换成这句，不是把断言改松去迁就实现——原来那个 `null`
/// 本身就是这条 U08 要修掉的现状。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1978_');
  });
  setUp(() {
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('烹饪模式四行之间有三条分隔线', (tester) async {
    await pump(tester, const CookSettingsPage());

    expect(find.byType(AppSwitchTile), findsNWidgets(4));
    expect(
      find.byType(M3EDivider),
      findsNWidgets(3),
      reason: '四行之间要有线，跟外观 / 数据 / 识别那几页一致',
    );
  });

  testWidgets('135% 下四行说明都是单行，图标落回文字块中线', (tester) async {
    await pump(tester, const CookSettingsPage());

    const rows = <(String, String?, IconData)>[
      ('保持屏幕常亮', '做菜时不让屏幕自动熄灭', Icons.screen_lock_portrait_outlined),
      ('计时到点响提示音', '跟系统闹钟音量', Icons.volume_up_outlined),
      ('计时到点震动', '手机端生效', Icons.vibration),
      ('到点系统通知', '切到后台或锁屏也能提醒', Icons.notifications_active_outlined),
    ];

    for (final row in rows) {
      final titleFinder = find.text(row.$1);
      expect(titleFinder, findsOneWidget, reason: '「${row.$1}」应该在这页上');

      var top = tester.getRect(titleFinder).top;
      var bottom = tester.getRect(titleFinder).bottom;
      final sub = row.$2;
      if (sub != null) {
        final subFinder = find.text(sub);
        expect(subFinder, findsOneWidget, reason: '「$sub」应该在这页上');
        final size = tester.getSize(subFinder);
        // 135% 下 14 号字单行约 26–28 逻辑像素，两行会到 50 以上
        expect(
          size.height,
          lessThan(36),
          reason: '「$sub」渲染成 ${size.height} 高，已经折行了',
        );
        bottom = tester.getRect(subFinder).bottom;
      }

      final icon = tester
          .widgetList<Icon>(find.byType(Icon))
          .where((i) => i.icon == row.$3)
          .toList();
      expect(icon, hasLength(1), reason: '「${row.$1}」左侧图标应该在');
      final iconCenter = tester.getCenter(find.byWidget(icon.first));
      final mid = (top + bottom) / 2;
      expect(
        (iconCenter.dy - mid).abs(),
        lessThan(8),
        reason:
            '「${row.$1}」的图标中心 ${iconCenter.dy} 与文字块中线 $mid 差 '
            '${(iconCenter.dy - mid).abs().toStringAsFixed(1)}',
      );
    }
  });

  testWidgets('「（Android）」这种括注不再挂在说明里', (tester) async {
    await pump(tester, const CookSettingsPage());

    final withParen = tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => (t.data ?? '').contains('（Android）'))
        .toList();
    expect(withParen, isEmpty, reason: '这个 App 只有 Android 版，括注是废话还挤行');
  });

  testWidgets('备份目录两处都写 Download', (tester) async {
    await pump(tester, const DataSettingsPage());

    final notes = tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => (t.data ?? '').contains('recipe_book_backup'))
        .toList();
    expect(notes, isNotEmpty, reason: '文件数那句不能凭空消失');

    for (final t in notes) {
      expect(
        t.data!.startsWith('Download/'),
        isTrue,
        reason: '「${t.data}」用的是「下载/」，而同屏那行标题写的是「备份到 Download」',
      );
      expect(t.data!.contains('下载/'), isFalse);
    }

    // 折行与否没法在这里量：测试字体是 Ahem，每个字符都是方块，拉丁字母也被算成
    // 全宽，量出来的行数比真机多。这句用「：」「·」收短后的实际行数，看巡检的
    // 05-数据与备份.png。
  });
}
