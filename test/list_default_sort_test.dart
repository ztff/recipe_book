import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/recipe_card.dart';
import 'package:recipe_book/widgets/today_card.dart';

void main() {
  testWidgets('改设置里的默认排序，列表页立刻跟着换', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    addTearDown(() => appSettings.value = const AppSettings());

    db.saveRecipe(
      RecipeDraft(
        name: 'a汤',
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '随便炒')],
      ),
      '',
    );
    final b = db.saveRecipe(
      RecipeDraft(
        name: 'b汤',
        ingredients: [DraftIngredient(name: '糖')],
        steps: [DraftStep(text: '随便煮')],
      ),
      '',
    );
    final c = db.saveRecipe(
      RecipeDraft(
        name: 'c汤',
        ingredients: [DraftIngredient(name: '醋')],
        steps: [DraftStep(text: '随便炖')],
      ),
      '',
    );
    // b 做 5 次、c 做 1 次：按「做得多」时 b 一定在 c 前，两种排序互不混淆。
    for (var i = 0; i < 5; i++) {
      db.markCooked(b, 4, null);
    }
    db.markCooked(c, 3, null);

    // 默认排序 = 按名称
    appSettings.value = const AppSettings(defaultSort: 'name');
    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();
    expect(_cardNames(tester), _withoutToday(tester, ['a汤', 'b汤', 'c汤']));

    // 用户在设置页把默认排序改成「做得多」：b（5 次）应该排到前面
    appSettings.value = const AppSettings(defaultSort: 'cook');
    await tester.pumpAndSettle();

    expect(_cardNames(tester), _withoutToday(tester, ['b汤', 'c汤', 'a汤']),
        reason: '列表页常驻在 IndexedStack 里不会重建，必须靠监听设置来更新排序');
  });
}

/// 列表里的卡片名（不含顶部「今天」卡）。
///
/// 有图的菜走大图卡 `RecipeCard`，没图的走纸面清单行 `RecipeListRow`（1.9.44 起；
/// 之前是紧凑行 `RecipeCompactTile`），所以按屏幕纵坐标把几种版式合并成一条顺序。
List<String> _cardNames(WidgetTester tester) {
  final spots = <(double, String)>[];
  for (final w in tester.widgetList<DishPlaceholderCard>(
    find.byType(DishPlaceholderCard),
  )) {
    spots.add((tester.getTopLeft(find.byWidget(w)).dy, w.recipe.name));
  }
  for (final w in tester.widgetList<RecipeCard>(find.byType(RecipeCard))) {
    spots.add((tester.getTopLeft(find.byWidget(w)).dy, w.recipe.name));
  }
  for (final w
      in tester.widgetList<RecipeListRow>(find.byType(RecipeListRow))) {
    spots.add((tester.getTopLeft(find.byWidget(w)).dy, w.recipe.name));
  }
  for (final w
      in tester.widgetList<RecipeCompactTile>(find.byType(RecipeCompactTile))) {
    spots.add((tester.getTopLeft(find.byWidget(w)).dy, w.recipe.name));
  }
  spots.sort((a, b) => a.$1.compareTo(b.$1));
  return spots.map((e) => e.$2).toList();
}

/// 今日卡会把推的那道菜从列表里拿走（同一道菜不能一屏出现两次），
/// 所以断言期望值时要先把它去掉。
List<String> _withoutToday(WidgetTester tester, List<String> expected) {
  final cards = tester.widgetList<TodayCard>(find.byType(TodayCard));
  if (cards.isEmpty) return expected;
  final todayName = cards.first.recipe.name;
  expect(todayName, anyOf('b汤', 'c汤'), reason: '没做过的菜不会被推成「今天」');
  return expected.where((n) => n != todayName).toList();
}
