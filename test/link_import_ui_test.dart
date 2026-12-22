import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/link_import_dialog.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_buttons.dart';
import 'package:recipe_book/widgets/app_dialogs.dart';
import 'package:recipe_book/widgets/app_fields.dart';

/// 1.9.128：分享链接导入的界面入口与弹窗（不联网的部分）。
void main() {
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() => db.wipeAll());

  testWidgets('弹窗：输入链接点「导入」把原文带回去', (tester) async {
    String? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: AppTextButton(
              onPressed: () async {
                got = await showLinkImportDialog(context);
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('从链接导入'), findsOneWidget);

    final field = find.descendant(
      of: find.byType(AppAlertDialog),
      matching: find.byType(AppTextField),
    );
    await tester.enterText(field, '  https://m.xiachufang.com/recipe/103924989/  ');
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(got, 'https://m.xiachufang.com/recipe/103924989/');
  });

  testWidgets('编辑页：有导入入口，贴别的站链接给提示', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final id = db.saveRecipe(
      RecipeDraft(
        name: '测试菜',
        ingredients: [DraftIngredient(name: '盐', qty: 1, unit: '克')],
        steps: [DraftStep(text: '炒')],
      ),
      'ceshicai',
    );
    await tester.pumpWidget(MaterialApp(home: RecipeEditPage(recipeId: id)));
    await tester.pump();

    expect(find.byIcon(Icons.link), findsOneWidget);
    await tester.tap(find.byIcon(Icons.link));
    await tester.pumpAndSettle();
    expect(find.text('从链接导入'), findsOneWidget);

    final field = find.descendant(
      of: find.byType(AppAlertDialog),
      matching: find.byType(AppTextField),
    );
    await tester.enterText(field, 'https://example.com/recipe/1');
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();

    // 弹窗不关，直接在输入框下面报错；改成正确链接就能过
    expect(find.text('从链接导入'), findsOneWidget);
    expect(find.textContaining('没认出菜谱链接'), findsOneWidget);
    await tester.enterText(field, 'https://m.xiachufang.com/recipe/103924989/');
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(find.text('从链接导入'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('弹窗：微信小程序短链给出明确提示，不关弹窗', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: AppTextButton(
              onPressed: () => showLinkImportDialog(context),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(AppAlertDialog),
      matching: find.byType(AppTextField),
    );
    await tester.enterText(field, '#小程序://下厨房/菜谱/abcdef123456');
    await tester.pump();
    expect(find.text('这是微信小程序短链，请改用截图识别或网页链接'), findsOneWidget);
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(find.text('从链接导入'), findsOneWidget);
    expect(find.text('这是微信小程序短链，请改用截图识别或网页链接'), findsOneWidget);
  });

  testWidgets('弹窗：懒饭分享链接也能带回去', (tester) async {
    String? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: AppTextButton(
              onPressed: () async {
                got = await showLinkImportDialog(context);
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(AppAlertDialog),
      matching: find.byType(AppTextField),
    );
    await tester.enterText(
      field,
      '  https://lanfanapp.com/recipe/1165/?from=app  ',
    );
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(got, 'https://lanfanapp.com/recipe/1165/?from=app');
  });

  testWidgets('弹窗：豆果和美食杰链接也能带回去', (tester) async {
    String? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: AppTextButton(
              onPressed: () async {
                got = await showLinkImportDialog(context);
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(AppAlertDialog),
      matching: find.byType(AppTextField),
    );
    await tester.enterText(
      field,
      'https://m.douguo.com/cookbook/3361525.html',
    );
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(got, 'https://m.douguo.com/cookbook/3361525.html');

    got = null;
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    final field2 = find.descendant(
      of: find.byType(AppAlertDialog),
      matching: find.byType(AppTextField),
    );
    await tester.enterText(
      field2,
      'https://m.meishi.cc/html5/zuofa/congyoujuanbing_3.html',
    );
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(got, 'https://m.meishi.cc/html5/zuofa/congyoujuanbing_3.html');
  });

  testWidgets('弹窗：日日煮链接也能带回去', (tester) async {
    String? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: AppTextButton(
              onPressed: () async {
                got = await showLinkImportDialog(context);
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(AppAlertDialog),
      matching: find.byType(AppTextField),
    );
    await tester.enterText(
      field,
      'https://www.daydaycook.com/zh-Hans/recipe/banana-peanut-butter-toast',
    );
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(
      got,
      'https://www.daydaycook.com/zh-Hans/recipe/banana-peanut-butter-toast',
    );
  });

  testWidgets('弹窗：小红书链接也能带回去', (tester) async {
    String? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: AppTextButton(
              onPressed: () async {
                got = await showLinkImportDialog(context);
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(AppAlertDialog),
      matching: find.byType(AppTextField),
    );
    const xhs = 'https://www.xiaohongshu.com/explore/65f0a1b2c3d4e5f60718293a?xsec_token=ABC123';
    await tester.enterText(field, xhs);
    await tester.tap(find.text('导入'));
    await tester.pumpAndSettle();
    expect(got, xhs);
  });
}