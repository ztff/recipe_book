import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/cook/cook_mode_page.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/recipe_card.dart';

/// 1.9.3：长按卡片弹「开始做 / 加到采购清单」（1.9.132 起多一项「删除这道菜」）。
///
/// 首页撤掉「开始做」按钮之后，这里是唯一不用进详情就能开火的入口，
/// 所以两条路都得有人盯着：菜单得出来，两个选项都得真能走通。
void main() {
  /// 三道都有图：今日卡拿走一道，列表里还剩两张卡——不依赖"今天推哪道"。
  void seed() {
    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    addTearDown(() => appSettings.value = const AppSettings());
    appSettings.value = const AppSettings(defaultSort: 'name');
    appImageDir = Directory.systemTemp.createTempSync('long_press_');
    for (final name in ['a拌面', 'b牛腩', 'c鸡翅']) {
      db.saveRecipe(
        RecipeDraft(
          name: name,
          ingredients: [DraftIngredient(name: '盐')],
          steps: [DraftStep(text: '随便做')],
          imagePath: writeTestCover('cover.png'),
        ),
        '',
      );
    }
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();
    expect(find.byType(RecipeCard), findsWidgets, reason: '长按要有卡可按');
  }

  testWidgets('长按卡片弹出三项：开始做 / 加到采购清单 / 删除这道菜', (tester) async {
    seed();
    await open(tester);

    await tester.longPress(find.byType(RecipeCard).first);
    await tester.pumpAndSettle();

    expect(find.text('开始做'), findsOneWidget);
    expect(find.text('加到采购清单'), findsOneWidget);
    expect(find.text('删除这道菜'), findsOneWidget);
  });

  testWidgets('菜单里点「删除这道菜」：先二次确认，确认后删库并从列表消失', (tester) async {
    seed();
    await open(tester);
    final before = tester.widgetList(find.byType(RecipeCard)).length;
    final totalBefore = app.appDb.allRecipes().length;

    await tester.longPress(find.byType(RecipeCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除这道菜'));
    await tester.pumpAndSettle();

    // 先弹确认框，不直接删
    expect(find.text('删除这道菜？'), findsOneWidget);
    expect(app.appDb.allRecipes().length, totalBefore);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(app.appDb.allRecipes().length, totalBefore - 1);
    expect(tester.widgetList(find.byType(RecipeCard)).length, before - 1);
  });

  testWidgets('菜单里点「删除这道菜」再点取消：什么都不删', (tester) async {
    seed();
    await open(tester);
    final totalBefore = app.appDb.allRecipes().length;

    await tester.longPress(find.byType(RecipeCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除这道菜'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(app.appDb.allRecipes().length, totalBefore);
    expect(find.text('删除这道菜？'), findsNothing);
  });

  testWidgets('菜单里点「开始做」直接进烹饪模式', (tester) async {
    seed();
    await open(tester);

    await tester.longPress(find.byType(RecipeCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始做'));
    await tester.pumpAndSettle();

    expect(find.byType(CookModePage), findsOneWidget,
        reason: '不用先进详情，长按一次就能开火');
  });

  testWidgets('菜单里点「加到采购清单」，走的是原来那道份量确认', (tester) async {
    seed();
    await open(tester);

    await tester.longPress(find.byType(RecipeCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('加到采购清单'));
    await tester.pumpAndSettle();

    expect(find.text('追加'), findsOneWidget,
        reason: '长按不再直接落库，仍然先问份量与追加/替换');
  });
}
