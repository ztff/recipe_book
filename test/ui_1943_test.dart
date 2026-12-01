import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';

import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/stats/stats_page.dart';
import 'package:recipe_book/main.dart' as app;

/// 1.9.43：统计页的「菜谱构成」条（体检方案 §1.3 的可选加强项）。
void main() {
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() => db.wipeAll());

  void add(String name, String cuisine) {
    db.saveRecipe(
      RecipeDraft(
        name: name,
        cuisine: cuisine,
        ingredients: [DraftIngredient(name: '料', qty: 1, unit: '份')],
        steps: [DraftStep(text: '随便一步')],
      ),
      name,
    );
  }

  test('菜系计数：多的在前，空菜系归「家常」', () {
    add('a', '家常');
    add('b', '家常');
    add('c', '川菜');
    add('d', '');
    add('e', '粤菜');

    final s = db.queryStats();
    expect(s.cuisineCounts, [
      (cuisine: '家常', count: 3),
      (cuisine: '川菜', count: 1),
      (cuisine: '粤菜', count: 1),
    ], reason: '空字符串并进「家常」，同数量按名字排');

    // 一条菜谱都没有时不该造出「家常 0」这种档
    db.wipeAll();
    expect(db.queryStats().cuisineCounts, isEmpty);
  });

  testWidgets('统计页画出构成条与图例', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    add('红烧排骨', '家常');
    add('小炒黄牛肉', '湘菜');
    add('白灼虾', '粤菜');
    // 有做菜记录才走到「有数据」那一支（否则是虚线引导卡）
    final id = db.queryRecipes().first.id;
    db.markCooked(id, 5, null);

    await tester.pumpWidget(const MaterialApp(home: StatsPage()));
    await tester.pumpAndSettle();

    expect(find.text('菜谱构成'), findsOneWidget);
    expect(find.text('3 道 · 3 个菜系'), findsOneWidget);
    expect(find.text('家常 1'), findsOneWidget);
    expect(find.text('湘菜 1'), findsOneWidget);
    expect(find.text('粤菜 1'), findsOneWidget);

    // 三段 8dp 的条：按 flex 分配，和菜系数量对齐
    final bands = find.byWidgetPredicate((w) {
      if (w is! Container) return false;
      final c = w.constraints;
      final d = w.decoration;
      return c != null &&
          c.minHeight == 8 &&
          c.maxHeight == 8 &&
          d is BoxDecoration &&
          d.shape == BoxShape.rectangle;
    });
    expect(bands, findsNWidgets(3));
  });

  testWidgets('只有一种菜系时不画构成条', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    add('红烧排骨', '家常');
    add('番茄炒蛋', '家常');
    final id = db.queryRecipes().first.id;
    db.markCooked(id, 4, null);

    await tester.pumpWidget(const MaterialApp(home: StatsPage()));
    await tester.pumpAndSettle();

    expect(
      find.text('菜谱构成'),
      findsNothing,
      reason: '一根满宽的实心条读不出构成，只会被当成分隔线',
    );
  });

  testWidgets('六种菜系只画四段，剩下的并成「其他」', (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final c in ['家常', '川菜', '粤菜', '湘菜', '江浙', '鲁菜']) {
      add('菜$c', c);
    }
    final id = db.queryRecipes().first.id;
    db.markCooked(id, 5, null);

    await tester.pumpWidget(const MaterialApp(home: StatsPage()));
    await tester.pumpAndSettle();

    expect(find.text('6 道 · 6 个菜系'), findsOneWidget);
    expect(find.text('其他 2'), findsOneWidget, reason: '第 5、6 档并成一条');
  });
}
