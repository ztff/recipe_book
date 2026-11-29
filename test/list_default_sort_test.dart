import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/recipe_card.dart';

void main() {
  testWidgets('改设置里的默认排序，列表页立刻跟着换', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    addTearDown(() => appSettings.value = const AppSettings());

    final a = db.saveRecipe(
      RecipeDraft(
        name: 'a汤',
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '随便炒')],
      ),
      '',
    );
    final b = db.saveRecipe(
      RecipeDraft(
        name: 'z汤',
        ingredients: [DraftIngredient(name: '糖')],
        steps: [DraftStep(text: '随便煮')],
      ),
      '',
    );
    db.markCooked(b, 5, null);
    expect(a, isNot(b));

    // 默认排序 = 按名称：「a汤」在前（a 的字符码比 z 小）
    appSettings.value = const AppSettings(defaultSort: 'name');
    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();
    expect(_firstCardName(tester), 'a汤');

    // 用户在设置页把默认排序改成「做得多」：「z汤」做过一次，应排到前面
    appSettings.value = const AppSettings(defaultSort: 'cook');
    await tester.pumpAndSettle();

    expect(_firstCardName(tester), 'z汤',
        reason: '列表页常驻在 IndexedStack 里不会重建，必须靠监听设置来更新排序');
  });
}

String _firstCardName(WidgetTester tester) =>
    tester.widgetList<RecipeCard>(find.byType(RecipeCard)).first.recipe.name;
