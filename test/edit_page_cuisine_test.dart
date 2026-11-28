import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/main.dart' as app;

void main() {
  testWidgets('菜系/口味是预设外的值时，编辑页能正常打开', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    app.appDb = AppDb.memory();
    final id = app.appDb.saveRecipe(
      RecipeDraft(
        name: '白切鸡',
        cuisine: '粤式',
        taste: '葱姜',
        ingredients: [DraftIngredient(name: '鸡', qty: 1, unit: '只')],
        steps: [DraftStep(text: '浸熟')],
      ),
      'baiqieji',
    );

    await tester.pumpWidget(MaterialApp(home: RecipeEditPage(recipeId: id)));
    await tester.pump();

    expect(tester.takeException(), isNull,
        reason: '预设外的菜系不能让 DropdownButton 断言失败');
    expect(find.text('粤式'), findsWidgets, reason: '原值要能显示出来');
    expect(find.text('葱姜'), findsWidgets);
  });
}
