import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/stats/stats_page.dart';
import 'package:recipe_book/main.dart' as app;

RecipeDraft _draft() => RecipeDraft(
  name: '红烧排骨',
  ingredients: [DraftIngredient(name: '排骨', qty: 800, unit: '克')],
  steps: [DraftStep(text: '焯水')],
);

void main() {
  testWidgets('做完菜后统计页当场刷新，不用重启', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    app.appDb = AppDb.memory();
    final id = app.appDb.saveRecipe(_draft(), 'hongshaopaigu');

    // 用 IndexedStack 复刻首页的真实结构：页面常驻，不会因为切 tab 重建。
    Widget home() => MaterialApp(
      home: IndexedStack(index: 0, children: const [StatsPage()]),
    );

    await tester.pumpWidget(home());
    await tester.pump();
    // 1.8.92 起矩阵卡里数字和单位是两段文字（单位用 Label 字号），
    // 所以这里断言数字本身，不再拼 "0 次"。
    expect(find.text('0'), findsWidgets);
    expect(find.text(' 次'), findsWidgets);
    // 统计页只留一张矩阵卡，空态用一句白话说明，不再有列表卡。
    // ⚠️ 规格变更（1.9.126 U20o）：卡标题从「还没有做过菜」改成「做完第一道就有数了」，
    // 因为矩阵第一行的「0 次 · 做过」已经说过一遍。
    expect(find.textContaining('做完第一道就有数了'), findsOneWidget);

    app.appDb.markCooked(id, 5, null);
    await tester.pump();
    // 1.8.5 起统计数字是滚上去的，要等动画走完才是终值；
    // 「当场刷新」的意思仍是不用重启、流一推就到，不是"零毫秒跳字"。
    await tester.pumpAndSettle();

    expect(find.text('1'), findsWidgets, reason: '做过次数要立刻变成 1');
    expect(find.text('5.0'), findsOneWidget, reason: '平均分要立刻出现');
    expect(find.text('红烧排骨'), findsWidgets);
    expect(find.textContaining('还没有做过菜'), findsNothing);
    expect(
      find.textContaining('做完第一道就有数了'),
      findsNothing,
      reason: '有记录之后引导卡整块消失',
    );
  });
}
