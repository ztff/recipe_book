import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/recipe_share_text.dart';
import 'package:recipe_book/core/system_share.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.151：单条菜谱纯文本分享。
///
/// - 纯文本只带菜谱内容：菜名、分类用时份量、简介、按组用料、步骤、小贴士；
///   不带 id / 图片路径 / 收藏想做等本机状态。
/// - 复用详情页当前份量换算用料。
/// - 详情页「更多」：复制菜谱文本全平台可用；「分享到其他应用」仅 Android
///   调起系统分享面板。
void main() {
  late AppDb db;
  late Directory tmp;

  setUp(() {
    db = AppDb.memory();
    app.appDb = db;
    appSettings.value = const AppSettings();
    tmp = Directory.systemTemp.createTempSync('share_text_');
    appImageDir = tmp;
  });

  tearDown(() {
    appSettings.value = const AppSettings();
    db.close();
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  int seedFull() => db.saveRecipe(
    RecipeDraft(
      name: '红烧肉',
      description: '肥而不腻的家常菜',
      cuisine: '家常',
      taste: '咸鲜',
      difficulty: 2,
      minutes: 60,
      servings: 2,
      tips: '小火慢炖。\n最后收汁。',
      ingredients: [
        DraftIngredient(name: '生抽', grp: '调料', qty: 2, unit: '汤匙'),
        DraftIngredient(name: '五花肉', grp: '主料', qty: 300, unit: '克'),
        DraftIngredient(name: '盐', grp: '调料', qty: null, unit: '适量'),
        DraftIngredient(name: '葱段', grp: '辅料', qty: 2, unit: '根'),
        DraftIngredient(name: '陈皮', grp: '香料', qty: 1, unit: '片'),
      ],
      steps: [
        DraftStep(text: '五花肉切块焯水。'),
        DraftStep(text: '加调料炖 60 分钟。\n中途翻动一次。'),
      ],
    ),
    'hong shao rou',
  );

  const fullExpected = '''【红烧肉】
家常 · 咸鲜 · 60 分钟 · 4 人份 · 适中

肥而不腻的家常菜

用料
主料：
- 五花肉 600 克
辅料：
- 葱段 4 根
调料：
- 生抽 4 汤匙
- 盐 适量
香料：
- 陈皮 2 片

做法
1. 五花肉切块焯水。
2. 加调料炖 60 分钟。
   中途翻动一次。

小贴士
小火慢炖。
最后收汁。''';

  test('formatRecipeShareText：按份量换算、按组归拢、步骤编号、带小贴士', () {
    final detail = db.detail(seedFull())!;
    expect(
      formatRecipeShareText(detail, servings: 4),
      fullExpected,
      reason: '主料/辅料/调料在前、自定义组在后；用料随份量从 2 人份换算到 4 人份',
    );
    expect(formatRecipeShareText(detail), contains('· 2 人份 ·'));
    expect(formatRecipeShareText(detail), contains('- 五花肉 300 克'));
    expect(
      formatRecipeShareText(detail),
      isNot(contains('红烧肉\n家常')),
      reason: '标题和元信息之间不空行',
    );
    expect(formatRecipeShareText(detail).endsWith('\n'), isFalse);
  });

  test('formatRecipeShareText：没简介没用料没步骤时只留标题和元信息，菜名空白有兜底', () {
    final id = db.saveRecipe(
      RecipeDraft(
        name: '   ',
        cuisine: '其他',
        taste: '清淡',
        difficulty: 3,
        minutes: 10,
        servings: 1,
        ingredients: [DraftIngredient(name: '   ')],
        steps: [DraftStep(text: '  ')],
      ),
      '',
    );
    expect(
      formatRecipeShareText(db.detail(id)!),
      '【未命名菜谱】\n其他 · 清淡 · 10 分钟 · 1 人份 · 有点难',
    );
  });

  test('系统分享：非 Android 或空文本不调通道，直接返回 false', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(canShareTextToSystem, isFalse);
    expect(await shareTextToSystem('红烧肉'), isFalse);

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(canShareTextToSystem, isTrue);
    expect(await shareTextToSystem('   '), isFalse);
  });

  group('详情页「更多」菜单', () {
    testWidgets('Android：复制菜谱文本到剪贴板，分享到其他应用调起系统分享', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      final id = seedFull();
      String? clipboardText;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      const shareChannel = MethodChannel('yg/share');
      final shareCalls = <MethodCall>[];
      messenger.setMockMethodCallHandler(shareChannel, (call) async {
        shareCalls.add(call);
        return true;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(shareChannel, null),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: RecipeDetailPage(recipeId: id),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.text('复制菜谱文本'), findsOneWidget);
      expect(find.text('分享到其他应用'), findsOneWidget);
      expect(find.text('发给附近设备'), findsOneWidget);
      expect(find.text('删除这道菜'), findsOneWidget);

      await tester.tap(find.text('复制菜谱文本'));
      await tester.pumpAndSettle();
      expect(find.text('已复制菜谱文本'), findsOneWidget);
      expect(
        clipboardText,
        formatRecipeShareText(db.detail(id)!, servings: 2),
        reason: '复制的是详情页当前份量（默认 2 人份）的完整纯文本',
      );
      expect(clipboardText, contains('【红烧肉】'));
      expect(clipboardText, contains('五花肉 300 克'));
      expect(clipboardText, contains('2. 加调料炖 60 分钟。\n   中途翻动一次。'));
      expect(clipboardText, isNot(contains('红烧肉\n家常')));

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('分享到其他应用'));
      await tester.pumpAndSettle();
      expect(shareCalls, hasLength(1));
      expect(shareCalls.single.method, 'shareText');
      final args = shareCalls.single.arguments as Map;
      expect(args['title'], '红烧肉');
      expect(args['text'], clipboardText);
    });

    testWidgets('Android：系统分享失败时提示可改用复制', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      final id = seedFull();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const shareChannel = MethodChannel('yg/share');
      messenger.setMockMethodCallHandler(shareChannel, (call) async => false);
      addTearDown(
        () => messenger.setMockMethodCallHandler(shareChannel, null),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: RecipeDetailPage(recipeId: id),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('分享到其他应用'));
      await tester.pumpAndSettle();
      expect(find.text('没能打开系统分享，可改用「复制菜谱文本」'), findsOneWidget);
    });

    testWidgets('Windows 桌面端：有复制菜谱文本，不显示系统分享', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      final id = seedFull();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: RecipeDetailPage(recipeId: id),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.text('复制菜谱文本'), findsOneWidget);
      expect(find.text('发给附近设备'), findsOneWidget);
      expect(find.text('删除这道菜'), findsOneWidget);
      expect(find.text('分享到其他应用'), findsNothing);
    });
  });
}