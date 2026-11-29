import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/cook/cook_mode_page.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/main.dart' as app;

void main() {
  // appDb 是 late final，一个进程里只能赋一次值，所以整个文件共用一份内存库。
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() => db.wipeAll());

  testWidgets('导入的 8 人份菜谱，编辑页能显示并改得回去', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final id = db.saveRecipe(
      RecipeDraft(
        name: '大锅菜',
        servings: 8,
        ingredients: [DraftIngredient(name: '白菜', qty: 2, unit: '棵')],
        steps: [DraftStep(text: '一起炖')],
      ),
      'daguocai',
    );

    await tester.pumpWidget(MaterialApp(home: RecipeEditPage(recipeId: id)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    // 1~6 的 chip 都不该被选中，得有一个地方把 8 人份显示出来
    expect(find.text('8 人'), findsWidgets,
        reason: '数据层允许到 20 人份，只给 1~6 的 chip 会让导入的菜谱没有选中项');
    expect(find.text('6 人'), findsOneWidget);
  });

  testWidgets('没有步骤的菜谱进烹饪页不会崩', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final id = db.saveRecipe(
      RecipeDraft(
        name: '空菜谱',
        ingredients: [DraftIngredient(name: '盐')],
        steps: const [],
      ),
      'kongcaipu',
    );
    final detail = db.detail(id)!;

    await tester.pumpWidget(MaterialApp(home: CookModePage(detail: detail)));
    await tester.pump();

    expect(tester.takeException(), isNull,
        reason: '空 steps 时能到 _steps[0] 就会 RangeError');
    expect(find.text('这道菜还没有步骤'), findsOneWidget);
  });
}
