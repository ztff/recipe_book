import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/widgets/app_fields.dart';
import 'package:recipe_book/main.dart' as app;

/// 1.9.111：真机上发现编辑页改了三屏内容，按一次返回就直接退出去，
/// 改动全丢且没有任何提示。这里钉住拦截行为。
void main() {
  late int id;

  setUpAll(() {
    app.appDb = AppDb.memory();
  });

  setUp(() {
    id = app.appDb.saveRecipe(
      RecipeDraft(
        name: '葱油拌面',
        cuisine: '江浙',
        taste: '咸鲜',
        ingredients: [DraftIngredient(name: '细面条', qty: 200, unit: '克')],
        steps: [DraftStep(text: '小葱切段，葱白葱绿分开。')],
      ),
      'congyoubanmian' + DateTime.now().microsecondsSinceEpoch.toString(),
    );
  });

  /// 从一个壳页 push 进编辑页，这样 pop 之后有地方可回，
  /// 也能证明「真的退出了」而不是只关了个弹窗。
  Future<void> openEditor(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(c).push(
                  MaterialPageRoute(
                    builder: (_) => RecipeEditPage(recipeId: id),
                  ),
                ),
                child: const Text('打开编辑页'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开编辑页'));
    await tester.pumpAndSettle();
  }

  /// 把菜名改成别的值。菜名框是表单里第一个输入框。
  Future<void> editName(WidgetTester tester, String v) async {
    await tester.enterText(find.byType(AppTextField).first, v);
    await tester.pumpAndSettle();
  }

  testWidgets('没改过就返回：直接退出，不问', (tester) async {
    await openEditor(tester);
    expect(find.text('编辑菜谱'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('还没保存'), findsNothing, reason: '什么都没改还弹窗就是骚扰');
    expect(find.text('编辑菜谱'), findsNothing, reason: '不脏就该直接退出去');
    expect(find.text('打开编辑页'), findsOneWidget);
  });

  testWidgets('改了菜名再返回：弹「还没保存」', (tester) async {
    await openEditor(tester);
    await editName(tester, '葱油拌面加蛋');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('还没保存'), findsOneWidget);
    expect(find.text('继续编辑'), findsOneWidget);
    expect(find.text('放弃'), findsOneWidget);
    // 弹窗还开着的时候，人应该还留在编辑页
    expect(find.text('编辑菜谱'), findsOneWidget);
  });

  testWidgets('点「继续编辑」：留在页面上', (tester) async {
    await openEditor(tester);
    await editName(tester, '葱油拌面加蛋');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();

    expect(find.text('还没保存'), findsNothing);
    expect(find.text('编辑菜谱'), findsOneWidget, reason: '点「继续编辑」不能把人退出去');
  });

  testWidgets('点「放弃」：真退出去', (tester) async {
    await openEditor(tester);
    await editName(tester, '葱油拌面加蛋');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();

    expect(find.text('编辑菜谱'), findsNothing);
    expect(find.text('打开编辑页'), findsOneWidget);
  });

  /// 只在后面多打一个空格不该算「改过」——指纹是按 trim 后比的，
  /// 否则手滑敲个空格再返回也要被问一遍。
  testWidgets('只多打一个空格：不算改过，不弹窗', (tester) async {
    await openEditor(tester);
    await editName(tester, '葱油拌面 ');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('还没保存'), findsNothing);
    expect(find.text('编辑菜谱'), findsNothing);
  });
}
