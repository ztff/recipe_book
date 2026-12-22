// 1.9.132（A）：编辑页文字排版对齐浏览页。
//
// 以前编辑页所有输入框都落到 M3E 基线 bodyLarge（16 / 24 / 字距 0.5），
// 浏览页却是 15 / 1.62（步骤）、15 / 1.4（用料）、15 / 1.55（小贴士），
// 菜名是 w600 的 20。这组把两边的字号、行高、字距钉死，防止再漂回去。

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_fields.dart';

void main() {
  late int id;

  setUpAll(() {
    app.appDb = AppDb.memory();
  });

  setUp(() {
    id = app.appDb.saveRecipe(
      RecipeDraft(
        name: '葱油拌面',
        description: '十分钟搞定的夜宵',
        tips: '面条别煮太软',
        cuisine: '江浙',
        taste: '咸鲜',
        ingredients: [DraftIngredient(name: '细面条', qty: 200, unit: '克')],
        steps: [DraftStep(text: '小葱切段，葱白葱绿分开。')],
      ),
      'congyoubanmian' + DateTime.now().microsecondsSinceEpoch.toString(),
    );
  });

  Future<void> openEditor(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: RecipeEditPage(recipeId: id)));
    await tester.pumpAndSettle();
  }

  TextStyle editableStyle(WidgetTester tester, String text) {
    final all = tester.widgetList<EditableText>(find.byType(EditableText));
    for (final e in all) {
      if (e.controller.text == text) return e.style;
    }
    fail('没找到内容为「$text」的输入框');
  }

  void expectType(TextStyle s, double size, double height, double spacing) {
    expect(s.fontSize, size);
    expect(s.height, height);
    expect(s.letterSpacing, spacing);
  }

  group('编辑页文字排版对齐浏览页', () {
    testWidgets('菜名 20 / 1.3 / w600 / 字距 0', (tester) async {
      await openEditor(tester);
      final s = editableStyle(tester, '葱油拌面');
      expectType(s, AppType.title, AppType.titleHeight, 0);
      expect(s.fontWeight, AppType.titleWeight);
    });

    testWidgets('说明与小贴士 15 / 1.55 / 字距 0', (tester) async {
      await openEditor(tester);
      for (final t in ['十分钟搞定的夜宵', '面条别煮太软']) {
        final s = editableStyle(tester, t);
        expectType(s, AppType.body, AppType.bodyHeight, 0);
        expect(s.fontWeight, AppType.bodyWeight);
      }
    });

    testWidgets('用料名称与数量 15 / 1.4 / 字距 0，单位文本同档', (tester) async {
      await openEditor(tester);
      for (final t in ['细面条', '200']) {
        final s = editableStyle(tester, t);
        expectType(s, AppType.body, 1.4, 0);
      }
      final unit = tester.widget<Text>(find.text('克'));
      expectType(unit.style!, AppType.body, 1.4, 0);
    });

    testWidgets('步骤正文 15 / 1.62 / 字距 0，与浏览页一致', (tester) async {
      await openEditor(tester);
      final s = editableStyle(tester, '小葱切段，葱白葱绿分开。');
      expectType(s, AppType.body, AppType.stepHeight, 0);
      expect(s.fontWeight, AppType.bodyWeight);
    });

    testWidgets('AppTextField 传了 textStyle 才覆盖基线，不传保持 M3E 默认', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AppTextField(controller: TextEditingController(text: '默认'), hint: '默认'),
                AppTextField(
                  controller: TextEditingController(text: '指定'),
                  textStyle: const TextStyle(fontSize: 15, height: 1.4, letterSpacing: 0),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(editableStyle(tester, '默认').fontSize, 16, reason: '不传时仍是 M3E 基线 bodyLarge');
      expectType(editableStyle(tester, '指定'), 15, 1.4, 0);
    });
  });
}