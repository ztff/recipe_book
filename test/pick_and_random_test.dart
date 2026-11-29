import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:recipe_book/core/random_pick.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/pick_recipes_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/features/shopping/shopping_plan.dart';
import 'package:recipe_book/main.dart' as app;

int _ribs(AppDb db) => db.saveRecipe(
      RecipeDraft(
        name: '红烧排骨',
        servings: 2,
        ingredients: [
          DraftIngredient(name: '猪肋排', qty: 500, unit: '克'),
          DraftIngredient(name: '生抽', qty: 3, unit: '汤匙', grp: '调料'),
        ],
        steps: [DraftStep(text: '焯水')],
      ),
      'hongshaopaigu',
    );

int _wings(AppDb db) => db.saveRecipe(
      RecipeDraft(
        name: '可乐鸡翅',
        servings: 2,
        ingredients: [
          DraftIngredient(name: '鸡翅', qty: 10, unit: '个'),
          DraftIngredient(name: '生抽', qty: 2, unit: '汤匙', grp: '调料'),
        ],
        steps: [DraftStep(text: '煎到金黄')],
      ),
      'kelejichi',
    );

void main() {
  // appDb 是 late final，一个进程里只能赋一次，整个文件共用一份内存库。
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() => db.wipeAll());

  group('采购清单计算', () {
    test('同名同单位的料并成一条，数量按份量缩放', () {
      final a = _ribs(db);
      final b = _wings(db);
      final items = planShopping(
        recipes: db.allRecipes(),
        servings: {a: 4, b: 2},
        ingredientsOf: db.ingredientsOf,
      );

      expect(items.firstWhere((i) => i.name == '猪肋排').qty, 1000,
          reason: '2 人份 500 克，按 4 人份翻倍');
      final soy = items.firstWhere((i) => i.name == '生抽');
      expect(soy.qty, 8, reason: '3 汤匙翻倍 + 2 汤匙原份 = 8');
      expect(soy.group, 2, reason: '调料排在主料、辅料之后');
      expect(items.first.group, 0, reason: '清单按分组排序');
    });

    test('追加把同名的量加起来，并把勾去掉', () {
      final id = db.addShoppingItem(name: '猪肋排', qty: 500, unit: '克');
      db.toggleShopping(id, true);

      final r = db.appendShopping([
        (name: '猪肋排', qty: 750, unit: '克', group: 0),
        (name: '鸡翅', qty: 10, unit: '个', group: 0),
      ]);

      expect(r.added, 1);
      expect(r.merged, 1);
      final ribs = db.shoppingItems().firstWhere((s) => s.name == '猪肋排');
      expect(ribs.qty, 1250);
      expect(ribs.checked, isFalse, reason: '又添了量说明还得再买');
    });
  });

  group('今天吃什么', () {
    test('挑不重复的菜，池子不够就有几道给几道', () {
      _ribs(db);
      _wings(db);
      final all = db.allRecipes();

      final two = pickRandomDishes(all, 2, random: Random(1));
      expect(two.length, 2);
      expect(two.map((r) => r.id).toSet().length, 2);

      final many = pickRandomDishes(all, 9, random: Random(1));
      expect(many.length, all.length, reason: '只有两道菜就不能挑出第三道');
    });

    test('exclude 生效；全被排除时退回整池，不会挑不出菜', () {
      _ribs(db);
      _wings(db);
      final all = db.allRecipes();
      final excluded = {all.first.id};

      final picked = pickRandomDishes(all, 2, random: Random(3), exclude: excluded);
      expect(picked.any((r) => excluded.contains(r.id)), isFalse);

      final fallback = pickRandomDishes(
        all,
        1,
        random: Random(3),
        exclude: all.map((r) => r.id).toSet(),
      );
      expect(fallback.length, 1);
    });

    test('刚做过的那道明显少出现', () {
      final a = _ribs(db);
      _wings(db);
      db.markCooked(a, null, null);

      var hit = 0;
      final rng = Random(42);
      for (var i = 0; i < 400; i++) {
        final picked = pickRandomDishes(db.allRecipes(), 1, random: rng);
        if (picked.single.id == a) hit++;
      }
      // 权重 0.2 : 1.0，理论约 17%；只要明显低于一半就说明加权在生效
      expect(hit, lessThan(200));
    });
  });

  group('选菜页', () {
    testWidgets('点卡片选中、可以返回选中的菜和份量', (tester) async {
      tester.view.physicalSize = const Size(460, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      _ribs(db);

      PickResult? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await Navigator.of(ctx).push<PickResult>(
                    MaterialPageRoute(builder: (_) => const PickRecipesPage()),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('红烧排骨'));
      await tester.pump();
      expect(find.text('已选 1 道 · 共 2 人份'), findsOneWidget);

      await tester.tap(find.text('追加'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.append, isTrue);
      expect(result!.dishes.single.name, '红烧排骨');
      expect(result!.dishes.single.servings, 2);
    });

    testWidgets('采购页的「今天吃什么」挑完直接出清单', (tester) async {
      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      _ribs(db);
      _wings(db);

      await tester.pumpWidget(const MaterialApp(home: ShoppingPage()));
      await tester.pump();

      await tester.tap(find.byTooltip('今天吃什么'));
      await tester.pumpAndSettle();
      expect(find.text('就这些'), findsOneWidget);

      await tester.tap(find.text('就这些'));
      await tester.pumpAndSettle();

      expect(db.shoppingItems(), isNotEmpty);
      expect(db.shoppingItems().any((s) => s.name == '猪肋排'), isTrue);
    });
  });
}
