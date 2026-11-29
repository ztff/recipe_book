import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/main.dart' as app;

void main() {
  // appDb 是 late final，一个进程里只能赋一次，整个文件共用一份内存库。
  late int id;

  setUpAll(() {
    app.appDb = AppDb.memory();
  });

  setUp(() {
    id = app.appDb.saveRecipe(
      RecipeDraft(
        name: '白切鸡',
        cuisine: '粤式',
        taste: '葱姜',
        ingredients: [DraftIngredient(name: '鸡', qty: 1, unit: '只')],
        steps: [DraftStep(text: '浸熟')],
      ),
      'baiqieji' + DateTime.now().microsecondsSinceEpoch.toString(),
    );
  });

  testWidgets('菜系/口味是预设外的值时，编辑页能正常打开', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(home: RecipeEditPage(recipeId: id)));
    await tester.pump();

    expect(tester.takeException(), isNull,
        reason: '预设外的菜系不能让下拉断言失败');
    expect(find.text('粤式'), findsWidgets, reason: '原值要能显示出来');
    expect(find.text('葱姜'), findsWidgets);
  });

  testWidgets('点菜系字段弹出选项，选完字段跟着变', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(home: RecipeEditPage(recipeId: id)));
    await tester.pump();

    // 字段上显示的是当前值；点一下弹出菜单
    await tester.tap(find.text('粤式').first);
    await tester.pumpAndSettle();

    // 菜单里的预设项都该在，包括换一个要能点
    expect(find.text('川菜'), findsOneWidget);
    await tester.tap(find.text('川菜'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('川菜'), findsOneWidget, reason: '选完字段上要换过来');
    expect(find.text('粤式'), findsNothing, reason: '选了新值，旧值就不该还留在字段上');
  });
}
