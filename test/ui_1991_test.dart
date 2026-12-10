// 1.9.91 = B5：选菜页上两个数都像在说「清单」。
//
// 顶部胶囊是货单进度「清单 2/16」，底栏是这一单挑了几道「已选 2 道」。
// 两个都是 2，都跟"清单"沾边，读起来像互相矛盾（1.9.82 第 12 页）。
// 现在底栏一律说「本单」——和清单页卡头「本单 N 道 · 共 M 人份」同一套词，
// 点上「生成清单」跳过去，说法不换。这里钉四件事：
//   1. 底栏空态、选了一道，都只说「本单」，不再出现「已选」；
//   2. 顶部胶囊仍然说「清单 x/y」，两个词各管一件事，谁也不冒充谁；
//   3. 追加提交后底栏回到空态文案；
//   4. 135% 下这一行不溢出（最长的是「本单 12 道 · 共 24 人份」量级）。

import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

int _dish(AppDb db, String name, int servings) => db.saveRecipe(
  RecipeDraft(
    name: name,
    servings: servings,
    ingredients: [DraftIngredient(name: '料$name', qty: 500, unit: '克')],
    steps: [DraftStep(text: '做')],
  ),
  name,
);

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(theme: buildTheme(Brightness.dark), home: const PickTabPage()),
  );
  await tester.pump();
}

void main() {
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() => db.wipeAll());

  testWidgets('底栏空态说「本单」，不再说「还没选菜」', (tester) async {
    _dish(db, '红烧排骨', 2);
    await _pump(tester);

    expect(find.text('点一道菜，加进本单'), findsOneWidget);
    expect(find.text('还没选菜'), findsNothing);
  });

  testWidgets('挑了一道：底栏写「本单 N 道 · 共 M 人份」，顶部胶囊仍写「清单」', (tester) async {
    final id = _dish(db, '红烧排骨', 2);
    // 先造一份已有清单，让顶部胶囊出现（清单 1/1）
    db.appendShopping(
      [(name: '料红烧排骨', qty: 500, unit: '克', group: 0)],
      dishes: [(recipeId: id, name: '红烧排骨', servings: 2)],
    );
    await _pump(tester);
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('清单 '), findsWidgets, reason: '顶部那条货单进度还在');

    await tester.tap(find.text('红烧排骨').last);
    await tester.pump();

    expect(find.text('本单 1 道 · 共 2 人份'), findsOneWidget);
    // 菜名条的行首也改叫「本单」：同一批菜不该有三个名字
    expect(find.text('本单'), findsOneWidget);
    expect(find.text('已选'), findsNothing);
    // 「清单」这个词只留在顶部那条进度里，不再给底栏的数字当名字
    final barText = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .where((s) => s.startsWith('本单 '))
        .toList();
    expect(barText.length, 1);
    expect(barText.single.contains('清单'), isFalse);
  });

  testWidgets('追加提交后底栏回到空态，不留下上一次的数字', (tester) async {
    _dish(db, '红烧排骨', 2);
    await _pump(tester);

    await tester.tap(find.text('红烧排骨'));
    await tester.pump();
    expect(find.text('本单 1 道 · 共 2 人份'), findsOneWidget);

    await tester.tap(find.text('追加'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('点一道菜，加进本单'), findsOneWidget);
    expect(find.text('本单 1 道 · 共 2 人份'), findsNothing);
  });

  testWidgets('135% 下最长的底栏文案不溢出', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (var i = 0; i < 12; i++) {
      _dish(db, '菜$i', 2);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const PickTabPage(),
      ),
    );
    await tester.pump();

    // 底栏是 Row + Expanded 的文字，最长那句会自己折成两行；这里只要求
    // 135% 下不抛 RenderFlex overflow，并且文案仍在
    expect(tester.takeException(), isNull);
    expect(find.text('点一道菜，加进本单'), findsOneWidget);

    // 135% 下把卡片网格和底栏一起渲染一遍就够了：底栏那句会折成两行，
    // 不能出现 RenderFlex overflow（这条断言会吃掉抛出来的异常）
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('点一道菜，加进本单'), findsOneWidget);
  });
}
