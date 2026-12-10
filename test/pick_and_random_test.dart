import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/nav_intents.dart';
import 'package:recipe_book/core/random_pick.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/features/shopping/shopping_plan.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/app_chips.dart';
import 'package:recipe_book/widgets/app_controls.dart';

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

      expect(
        items.firstWhere((i) => i.name == '猪肋排').qty,
        1000,
        reason: '2 人份 500 克，按 4 人份翻倍',
      );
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

      final picked = pickRandomDishes(
        all,
        2,
        random: Random(3),
        exclude: excluded,
      );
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

  group('清单记得这单做了什么菜', () {
    test('生成时把菜名快照存下来，再生成一次整份换掉', () {
      final a = _ribs(db);
      final b = _wings(db);
      db.replaceShopping(
        [(name: '猪肋排', qty: 500, unit: '克', group: 0)],
        dishes: [(recipeId: a, name: '红烧排骨', servings: 2)],
      );
      expect(db.shoppingPlan().single.name, '红烧排骨');
      expect(db.shoppingPlan().single.servings, 2);

      db.replaceShopping(
        [(name: '生抽', qty: 3, unit: '汤匙', group: 2)],
        dishes: [(recipeId: b, name: '可乐鸡翅', servings: 4)],
      );
      final plan = db.shoppingPlan();
      expect(plan.length, 1, reason: '换单不是叠加，旧的菜名要跟旧的料一起清掉');
      expect(plan.single.name, '可乐鸡翅');
      expect(plan.single.servings, 4);
    });

    test('追加同一道菜人份相加，不同菜往后排', () {
      final a = _ribs(db);
      final b = _wings(db);
      db.appendShopping(
        [(name: '猪肋排', qty: 500, unit: '克', group: 0)],
        dishes: [(recipeId: a, name: '红烧排骨', servings: 2)],
      );
      db.appendShopping(
        [(name: '猪肋排', qty: 500, unit: '克', group: 0)],
        dishes: [
          (recipeId: a, name: '红烧排骨', servings: 2),
          (recipeId: b, name: '可乐鸡翅', servings: 3),
        ],
      );
      final plan = db.shoppingPlan();
      expect(plan.length, 2, reason: '同一道菜不该出现两遍');
      expect(plan.first.name, '红烧排骨');
      expect(plan.first.servings, 4);
      expect(plan.last.name, '可乐鸡翅');
      expect(plan.last.servings, 3);
    });

    test('清空清单把菜名也清掉', () {
      final a = _ribs(db);
      db.replaceShopping(
        [(name: '猪肋排', qty: 500, unit: '克', group: 0)],
        dishes: [(recipeId: a, name: '红烧排骨', servings: 2)],
      );
      db.clearShopping();
      expect(db.shoppingItems(), isEmpty);
      expect(db.shoppingPlan(), isEmpty);
    });
  });

  group('选菜页', () {
    testWidgets('点卡片选中、顶部出菜名条，点追加直接并进清单', (tester) async {
      tester.view.physicalSize = const Size(460, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      _ribs(db);

      await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
      await tester.pump();

      await tester.tap(find.text('红烧排骨'));
      await tester.pump();
      // 一级页底部数字 + 顶部菜名条：两边都要看得见这道菜
      expect(find.text('本单 1 道 · 共 2 人份'), findsOneWidget);
      expect(find.text('红烧排骨 · 2 人份'), findsOneWidget);

      await tester.tap(find.text('追加'));
      await tester.pumpAndSettle();

      final items = db.shoppingItems();
      expect(items.any((s) => s.name == '猪肋排'), isTrue);
      expect(db.shoppingItems().isNotEmpty, isTrue);

      // 追加完已选要清掉，否则再点一次会把这批菜再加一遍、量直接翻倍
      expect(find.text('本单 1 道 · 共 2 人份'), findsNothing);
      // 1.9.124 批二 U12：空态并成一句方向。
      expect(find.text('点一道菜，加进本单'), findsOneWidget);
    });

    testWidgets('选了「4 人份」再点菜，选中的菜直接按 4 人份算', (tester) async {
      tester.view.physicalSize = const Size(460, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      _ribs(db);

      await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
      await tester.pump();

      await tester.tap(find.text('4 人份'));
      await tester.pump();
      // 1.9.51：说明那句并进了行首标签，当前按几人份改由胶囊的选中态表达
      expect(
        tester
            .widget<AppChoiceChip>(find.widgetWithText(AppChoiceChip, '4 人份'))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<AppChoiceChip>(find.widgetWithText(AppChoiceChip, '原份量'))
            .selected,
        isFalse,
      );

      await tester.tap(find.text('红烧排骨'));
      await tester.pump();
      expect(find.text('本单 1 道 · 共 4 人份'), findsOneWidget);
    });

    testWidgets('窄屏 + 大字号：按人数那行和卡片都不溢出', (tester) async {
      _ribs(db);
      _wings(db);
      for (final w in [320.0, 360.0, 411.0]) {
        tester.view.physicalSize = Size(w, 640);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.35;
        await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: w.toString() + ' 宽溢出');
        // 选一道，把「人份 ±」那一排也撑出来
        await tester.tap(find.text('红烧排骨'));
        await tester.pump();
        expect(
          tester.takeException(),
          isNull,
          reason: w.toString() + ' 宽选中后溢出',
        );
      }
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    testWidgets('「搜菜谱」只发跳转意图，本页不再自带搜索框', (tester) async {
      tester.view.physicalSize = const Size(460, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      _ribs(db);

      await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
      await tester.pump();

      // 搜索归菜谱页：本页不该出现搜索输入框
      expect(find.byType(EditableText), findsNothing);

      final before = recipeSearchRequests.value;
      await tester.tap(find.text('搜菜谱'));
      await tester.pump();
      expect(recipeSearchRequests.value, before + 1);
    });

    testWidgets('采购页的「今天吃什么」挑完直接出清单', (tester) async {
      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      _ribs(db);
      _wings(db);

      await tester.pumpWidget(const MaterialApp(home: ShoppingPage()));
      await tester.pump();

      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is AppIconButton && w.tooltip == '今天吃什么',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('就这些'), findsOneWidget);

      await tester.tap(find.text('就这些'));
      await tester.pumpAndSettle();

      expect(db.shoppingItems(), isNotEmpty);
      expect(db.shoppingItems().any((s) => s.name == '猪肋排'), isTrue);

      // 整份换掉，但给了一次后悔的机会
      expect(find.text('撤销'), findsOneWidget);
      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect(db.shoppingItems(), isEmpty);
    });
  });
}
