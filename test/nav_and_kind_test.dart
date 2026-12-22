import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/dish_kind.dart';
import 'package:recipe_book/core/nav_pages.dart';
import 'package:recipe_book/core/random_pick.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/features/settings/nav_order_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/app_controls.dart';

int _dish(AppDb db, String name, List<String> ingredients) => db.saveRecipe(
      RecipeDraft(
        name: name,
        servings: 2,
        ingredients: [
          for (final i in ingredients) DraftIngredient(name: i, qty: 1, unit: '份'),
        ],
        steps: [DraftStep(text: '做')],
      ),
      name,
    );

void main() {
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() {
    db.wipeAll();
    updateSettings(const AppSettings());
  });

  group('荤素判定', () {
    test('菜名一眼能看出来的：排骨是荤、西兰花是素、拌面是主食', () {
      expect(classifyDish(name: '红烧排骨'), DishKind.meat);
      expect(classifyDish(name: '可乐鸡翅'), DishKind.meat);
      expect(classifyDish(name: '蒜蓉西兰花'), DishKind.veg);
      expect(classifyDish(name: '麻婆豆腐'), DishKind.veg);
      expect(classifyDish(name: '葱油拌面'), DishKind.staple);
      expect(classifyDish(name: '蛋炒饭'), DishKind.staple);
    });

    test('蛋按素算；蚝油、鸡精这类调味料不会把菜算成荤', () {
      expect(classifyDish(name: '番茄炒蛋'), DishKind.veg);
      expect(classifyDish(name: '蚝油生菜'), DishKind.veg);
      expect(classifyDish(name: '鸡毛菜'), DishKind.veg);
    });

    test('菜名看不出来就看用料，用料也没有就是「其他」', () {
      expect(
        classifyDish(name: '蚂蚁上树', ingredients: const ['粉丝', '猪肉末']),
        DishKind.meat,
      );
      expect(
        classifyDish(name: '妈妈的味道', ingredients: const ['盐', '生抽']),
        DishKind.unknown,
      );
    });
  });

  group('随机挑菜的荤素搭配', () {
    test('挑 2 道一定一荤一素', () {
      _dish(db, '红烧排骨', ['猪肋排']);
      _dish(db, '可乐鸡翅', ['鸡翅']);
      _dish(db, '蒜蓉西兰花', ['西兰花']);
      _dish(db, '清炒生菜', ['生菜']);
      _dish(db, '葱油拌面', ['面条']);

      for (var seed = 0; seed < 12; seed++) {
        final picked = pickRandomDishes(
          db.allRecipes(),
          2,
          random: Random(seed),
          kindOf: (r) => classifyDish(
            name: r.name,
            ingredients: [for (final i in db.ingredientsOf(r.id)) i.name],
          ),
        );
        final kinds = [
          for (final r in picked)
            classifyDish(
              name: r.name,
              ingredients: [for (final i in db.ingredientsOf(r.id)) i.name],
            ),
        ];
        expect(kinds.contains(DishKind.meat), isTrue, reason: '至少一道荤');
        expect(kinds.contains(DishKind.veg), isTrue, reason: '至少一道素');
      }
    });

    test('某类不够就按现有的给，不硬凑也不卡死', () {
      _dish(db, '红烧排骨', ['猪肋排']);
      _dish(db, '可乐鸡翅', ['鸡翅']);

      final picked = pickRandomDishes(
        db.allRecipes(),
        2,
        random: Random(5),
        kindOf: (r) => classifyDish(name: r.name),
      );
      expect(picked.length, 2, reason: '没有素菜也得照常给两道荤');
    });

    test('关掉搭配就退回纯权重随机', () {
      final slots = balancedSlots(3);
      expect(slots.length, 3);
      expect(slots.where((s) => s == DishKind.meat).length, 1);
      expect(slots.where((s) => s == DishKind.veg).length, 1);
      expect(balancedSlots(6), isEmpty, reason: '6 道不做配比');
    });
  });

  group('手动指定荤素', () {
    test('存了 kind 就以手动值为准，自动判定让位', () {
      final id = db.saveRecipe(
        RecipeDraft(
          name: '妈妈的味道',
          kind: dishKindCode(DishKind.veg),
          ingredients: [
            DraftIngredient(name: '盐', qty: 1, unit: '勺'),
          ],
          steps: [DraftStep(text: '做')],
        ),
        'mamadeweidao',
      );
      final r = db.recipeById(id)!;
      expect(r.kind, 'veg');
      expect(
        resolveDishKind(code: r.kind, name: r.name),
        DishKind.veg,
        reason: '自动判只会给「其他」',
      );
      expect(classifyDish(name: r.name), DishKind.unknown);
    });

    test('没选过 kind 时照旧自动判定', () {
      final id = _dish(db, '红烧排骨', ['猪肋排']);
      final r = db.recipeById(id)!;
      expect(r.kind, '');
      expect(resolveDishKind(code: r.kind, name: r.name), DishKind.meat);
    });

    test('认不出的 kind 值当没选，不会抛错', () {
      expect(dishKindFromCode('bogus'), isNull);
      expect(dishKindFromCode(''), isNull);
      expect(
        resolveDishKind(code: 'bogus', name: '蒜蓉西兰花'),
        DishKind.veg,
      );
    });

    testWidgets('库里是认不出的 kind，编辑页当「自动」显示，不乱写「已手动设为」', (tester) async {
      // 模拟老版本或别处混进来的脏值
      final id = db.saveRecipe(
        RecipeDraft(
          name: '蒜蓉西兰花',
          kind: 'bogus',
          ingredients: [DraftIngredient(name: '西兰花', qty: 1, unit: '份')],
          steps: [DraftStep(text: '做')],
        ),
        'suanrongxilanhua',
      );

      await tester.pumpWidget(MaterialApp(home: RecipeEditPage(recipeId: id)));
      await tester.pumpAndSettle();

      // 「类型」在表单中段，先滚到能看见
      await tester.dragUntilVisible(
        find.text('类型'),
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('已手动设为'), findsNothing);
      expect(find.textContaining('自动判定'), findsOneWidget);
      expect(find.textContaining('素'), findsWidgets, reason: '自动判定出来是素');
    });
  });

  group('底部导航栏顺序', () {
    test('解析：认不出的丢掉、缺的补最后', () {
      final order = parseNavOrder('settings,bogus,pick');
      expect(order, [
        NavPage.settings,
        NavPage.pick,
        NavPage.recipes,
        NavPage.stats,
      ]);
    });

    test('存了再读回来顺序不变', () {
      final custom = [
        NavPage.pick,
        NavPage.recipes,
        NavPage.settings,
        NavPage.stats,
      ];
      updateSettings(appSettings.value.copyWith(navOrder: custom));
      loadSettings();
      expect(appSettings.value.navOrder, custom);
    });

    testWidgets('点一下箭头换一位，立刻写进设置', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: NavOrderSettingsPage()));
      await tester.pumpAndSettle();

      expect(appSettings.value.navOrder.first, NavPage.recipes);

      await tester.tap(find.byWidgetPredicate((w) => w is AppIconButton && w.tooltip == '下移').first);
      await tester.pumpAndSettle();

      expect(appSettings.value.navOrder.first, NavPage.pick);
      expect(appSettings.value.navOrder[1], NavPage.recipes,
          reason: '菜谱只是往后挪了一位，其它两个没动');
    });

    testWidgets('「恢复默认顺序」按钮上写的顺序和真的默认顺序一致', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: NavOrderSettingsPage()));
      await tester.pumpAndSettle();

      final label = [
        for (final p in kDefaultNavOrder) navPageLabel(p),
      ].join(' · ');
      // 1.9.127：默认顺序下禁用的是"恢复"这个动作，所以这时按钮不该再叫这个名字。
      // 也不带顺序清单——带上会多出一行字，135% 下被截成省略号。
      expect(find.text('已经是默认顺序'), findsOneWidget,
          reason: 'C4：灰着就得当行说清是谁按住的，不能只变灰');
      expect(find.text('恢复默认顺序（' + label + '）'), findsNothing);
    });

    testWidgets('动过一位之后按钮才变回「恢复默认顺序」', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: NavOrderSettingsPage()));
      await tester.pumpAndSettle();

      final label = [
        for (final p in kDefaultNavOrder) navPageLabel(p),
      ].join(' · ');

      await tester.tap(find
          .byWidgetPredicate((w) => w is AppIconButton && w.tooltip == '下移')
          .first);
      await tester.pumpAndSettle();

      expect(find.text('恢复默认顺序（' + label + '）'), findsOneWidget);
      expect(find.text('已经是默认顺序'), findsNothing);
    });
  });
}
