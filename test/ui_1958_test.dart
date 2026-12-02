import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/recipe_card.dart';
import 'package:recipe_book/widgets/today_card.dart';

import 'support/test_cover.dart';

/// 1.9.58：纸面版今日卡不再借 16:9，按文字量定高。
///
/// 1.9.57 给"有图"那张卡装了 320 上限，纸面版跟着一起被截住——可它本来
/// 就不该按图片比例算：卡上只有左上「今天做」和底部菜名 + 一句理由，
/// 1440 桌面实测 320 里空着两百多。这版纸面版按字号给高度，图片版权一列不动。
void main() {
  RecipeRow addRecipe(AppDb db, String name, {String? cover}) {
    final id = db.saveRecipe(
      RecipeDraft(
        name: name,
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '随便做')],
        imagePath: cover,
      ),
      '',
    );
    return db.queryRecipes().firstWhere((r) => r.id == id);
  }

  group('todayCardPaperHeight', () {
    test('100% 字号就是基准高度', () {
      expect(todayCardPaperHeight(1.0), kTodayCardPaperHeight);
      expect(kTodayCardPaperHeight, lessThan(kTodayCardMaxHeight));
    });

    test('跟着字号长，135% → 238，150% → 264', () {
      expect(todayCardPaperHeight(1.35), closeTo(237.6, 0.01));
      expect(todayCardPaperHeight(1.5), closeTo(264, 0.01));
      // 字号越大越高，但永远不超过 1.9.57 定的天花板
      expect(todayCardPaperHeight(1.8), lessThanOrEqualTo(kTodayCardMaxHeight));
    });

    test('再大的字号也压在 320 上', () {
      expect(todayCardPaperHeight(2.0), kTodayCardMaxHeight);
      expect(todayCardPaperHeight(3.5), kTodayCardMaxHeight);
    });

    test('缩放拿不到 / 偏小时回落到基准，不给空卡', () {
      expect(todayCardPaperHeight(0), kTodayCardPaperHeight);
      expect(todayCardPaperHeight(-1), kTodayCardPaperHeight);
      expect(todayCardPaperHeight(double.nan), kTodayCardPaperHeight);
      expect(todayCardPaperHeight(double.infinity), kTodayCardPaperHeight);
      // 85% 字号不跟着缩：再矮就压字了，基准是下限
      expect(todayCardPaperHeight(0.85), kTodayCardPaperHeight);
    });
  });

  group('纸面版实测', () {
    testWidgets('1440 宽：纸面卡 176，不再是 320', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDb.memory();
      app.appDb = db;
      addTearDown(db.close);
      final r = addRecipe(db, '蒸蛋');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodayCard(recipe: r, reason: '还没做过', onOpen: () {}),
          ),
        ),
      );
      await tester.pump();

      final box = tester.getSize(
        find.byKey(const ValueKey('today-card-paper-box')),
      );
      expect(box.height, closeTo(kTodayCardPaperHeight, 0.01));
      expect(box.height, lessThan(kTodayCardMaxHeight), reason: '不再撑到 320');
    });

    testWidgets('手机 392 宽：纸面卡也从 220 收到 176', (tester) async {
      tester.view.physicalSize = const Size(392, 872);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDb.memory();
      app.appDb = db;
      addTearDown(db.close);
      final r = addRecipe(db, '蒸蛋');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodayCard(recipe: r, reason: '还没做过', onOpen: () {}),
          ),
        ),
      );
      await tester.pump();

      final box = tester.getSize(
        find.byKey(const ValueKey('today-card-paper-box')),
      );
      expect(box.height, closeTo(kTodayCardPaperHeight, 0.01));
      expect(
        box.height,
        lessThan(392 / kCoverAspect - 20),
        reason: '不再是 16:9 的 220',
      );
    });

    testWidgets('135% 字号：纸面卡跟着长到 238，文字不溢出', (tester) async {
      tester.view.physicalSize = const Size(392, 872);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDb.memory();
      app.appDb = db;
      addTearDown(db.close);
      final r = addRecipe(db, '番茄土豆炖牛腩');

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
            child: Scaffold(
              body: TodayCard(recipe: r, reason: '12 天没做了', onOpen: () {}),
            ),
          ),
        ),
      );
      await tester.pump();

      final box = tester.getSize(
        find.byKey(const ValueKey('today-card-paper-box')),
      );
      expect(box.height, closeTo(237.6, 0.5));
      expect(tester.takeException(), isNull, reason: '长菜名两行也不该溢出');
    });

    testWidgets('有封面的那套皮肤完全没动：1440 还是 320', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDb.memory();
      app.appDb = db;
      addTearDown(db.close);
      appImageDir = Directory.systemTemp.createTempSync('ui_1958_');
      final r = addRecipe(db, '葱油拌面', cover: writeTestCover('c.png'));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TodayCard(recipe: r, reason: '还没做过', onOpen: () {}),
          ),
        ),
      );
      await tester.pump();

      final box = tester.getSize(find.byKey(const ValueKey('today-card-box')));
      expect(box.height, closeTo(kTodayCardMaxHeight, 0.01));
      expect(
        find.byKey(const ValueKey('today-card-paper-box')),
        findsNothing,
        reason: '有图走的还是原来那套',
      );
    });
  });

  testWidgets('1440×900 桌面首屏：纸面卡收窄后能露出四道菜', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    addTearDown(() => appSettings.value = const AppSettings());

    for (final name in [
      '葱油拌面',
      '番茄牛腩汤',
      '可乐鸡翅',
      '蒜蓉西兰花',
      '红烧排骨',
      '清蒸鲈鱼',
    ]) {
      addRecipe(db, name);
    }
    appSettings.value = const AppSettings(defaultSort: 'name');

    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(const ValueKey('today-card-paper-box'))).height,
      closeTo(kTodayCardPaperHeight, 0.01),
    );

    final rows = <double>[
      for (final w in tester.widgetList<RecipeListRow>(
        find.byType(RecipeListRow),
      ))
        tester.getTopLeft(find.byWidget(w)).dy,
      for (final w in tester.widgetList<DishPlaceholderCard>(
        find.byType(DishPlaceholderCard),
      ))
        tester.getTopLeft(find.byWidget(w)).dy,
      for (final w in tester.widgetList<RecipeCard>(find.byType(RecipeCard)))
        tester.getTopLeft(find.byWidget(w)).dy,
      for (final w in tester.widgetList<RecipeCompactTile>(
        find.byType(RecipeCompactTile),
      ))
        tester.getTopLeft(find.byWidget(w)).dy,
    ];
    expect(
      rows.where((dy) => dy < 900).length,
      greaterThanOrEqualTo(3),
      reason:
          '1.9.57 时首屏只露两道，纸面版收窄后该看到四道；1.9.84 起第一道没图的菜'
          '顶成 16:9 色卡（220+文字 ≈ 330），桌面首屏占掉一个位置，所以是三道。'
          '手机上（390 宽、16:9 才 219）不受影响。',
    );
  });
}
