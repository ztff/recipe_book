import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/units.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/core/nav_intents.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/main.dart' as app;

/// M3E 的提示气泡不是 Material 的 `Tooltip`，`find.byTooltip` 匹配不到，
/// 按 message 自己找。
Finder _byTip(String message) => find.byWidgetPredicate(
      (w) => w is M3ETooltip && w.message == message,
      description: 'tooltip "$message"',
    );

int _seed(AppDb db) => db.saveRecipe(
      RecipeDraft(
        name: '红烧排骨',
        servings: 2,
        tags: const ['硬菜', '招待'],
        ingredients: [
          DraftIngredient(name: '猪肋排', qty: 500, unit: '克'),
          DraftIngredient(name: '生抽', qty: 3, unit: '汤匙', grp: '调料'),
          DraftIngredient(name: '冰糖', qty: 25, unit: '克', grp: '调料'),
        ],
        steps: [DraftStep(text: '焯水', timerSeconds: 300)],
      ),
      'hongshaopaigu',
    );

/// 1.9.41：标签不再占首页第二排胶囊，改从搜索框右侧的漏斗打开弹层。
Future<void> _pickTag(WidgetTester tester, String tag) async {
  await tester.tap(find.byIcon(Icons.filter_list));
  await tester.pumpAndSettle();
  await tester.tap(find.text('#' + tag));
  await tester.pump();
  // 点遮罩关掉弹层（弹层下面的列表已经跟着变了）
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  // appDb 是 late final，一个进程里只能赋一次，所以整个文件共用一份内存库。
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() => db.wipeAll());

  group('采购清单', () {
    test('清单里的数量按人看的写法取整，不出现 33.33 克这种', () {
      expect(formatQtyCoarse(33.33333, '克'), '33');
      expect(formatQtyCoarse(9.6666, '克'), '9.7');
      expect(formatQtyCoarse(2.6666, '汤匙'), '2.5');
      expect(formatQtyCoarse(1.3333, '颗'), '1.5');
      expect(formatQtyCoarse(6, '汤匙'), '6');
      expect(formatQtyCoarse(null, '克'), '');
    });
    test('重新生成时同名同单位的已买状态保住，改名的项按新项处理', () {
      db.replaceShopping([
        (name: '猪肋排', qty: 500, unit: '克', group: 0),
        (name: '生抽', qty: 3, unit: '汤匙', group: 2),
      ]);
      final ribs = db.shoppingItems().firstWhere((s) => s.name == '猪肋排');
      db.toggleShopping(ribs.id, true);

      // 需求量没变：勾保住
      final kept = db.replaceShopping([
        (name: '猪肋排', qty: 500, unit: '克', group: 0),
        (name: '冰糖', qty: 25, unit: '克', group: 2),
      ]);

      expect(kept, 1, reason: '猪肋排在两批里都有、量也没变，勾要保住');
      final after = db.shoppingItems();
      expect(after.firstWhere((s) => s.name == '猪肋排').checked, isTrue);
      expect(after.firstWhere((s) => s.name == '猪肋排').qty, 500);
      expect(after.firstWhere((s) => s.name == '冰糖').checked, isFalse);
      expect(after.any((s) => s.name == '生抽'), isFalse, reason: '这次没选的项要清掉');
    });

    test('需求量涨上去了，勾要放开、已买量留着算「还差多少」', () {
      db.replaceShopping([(name: '猪肋排', qty: 500, unit: '克', group: 0)]);
      final ribs = db.shoppingItems().single;
      db.toggleShopping(ribs.id, true);
      expect(db.shoppingItems().single.boughtQty, 500);

      // 从 2 人份改成 3 人份：500 克变成 750 克，500 克买的还不够
      final kept = db.replaceShopping([(name: '猪肋排', qty: 750, unit: '克', group: 0)]);
      final s = db.shoppingItems().single;
      expect(kept, 0, reason: '没买够就不能算已买');
      expect(s.checked, isFalse);
      expect(s.boughtQty, 500, reason: '已经买回家的 500 克不能忘');
      expect(s.stillNeed, 250);

      // 又改成 500 克（或更少）：买够了，重新勾上
      db.replaceShopping([(name: '猪肋排', qty: 400, unit: '克', group: 0)]);
      final t = db.shoppingItems().single;
      expect(t.checked, isTrue);
      expect(t.stillNeed, isNull);
    });

    test('追加同一样东西时不清掉已买记录，只把「还差」写出来', () {
      db.replaceShopping([(name: '生抽', qty: 3, unit: '汤匙', group: 2)]);
      final s = db.shoppingItems().single;
      db.toggleShopping(s.id, true);

      db.appendShopping([(name: '生抽', qty: 2, unit: '汤匙', group: 2)]);
      final after = db.shoppingItems().single;
      expect(after.qty, 5);
      expect(after.checked, isFalse, reason: '量又添了，还得再买');
      expect(after.boughtQty, 3);
      expect(after.stillNeed, 2);
    });

    test('整组勾/取消一次改完，已买量和勾一起对上', () {
      db.replaceShopping([
        (name: '猪肋排', qty: 500, unit: '克', group: 0),
        (name: '嫩豆腐', qty: 400, unit: '克', group: 0),
      ]);
      final ids = [for (final s in db.shoppingItems()) s.id];

      db.setShoppingChecked(ids, true);
      final all = db.shoppingItems();
      expect(all.every((s) => s.checked), isTrue);
      expect(all.every((s) => s.boughtQty == s.qty), isTrue, reason: '勾上要记下买了多少');

      db.setShoppingChecked(ids, false);
      final off = db.shoppingItems();
      expect(off.every((s) => !s.checked), isTrue);
      expect(off.every((s) => s.boughtQty == null), isTrue, reason: '取消要清掉已买记录');

      db.setShoppingChecked(const [], true); // 空列表不该炸
    });

    testWidgets('点分组标题：一组全勾上，再点全部取消', (tester) async {
      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      db.replaceShopping([
        (name: '猪肋排', qty: 500, unit: '克', group: 0),
        (name: '嫩豆腐', qty: 400, unit: '克', group: 0),
        (name: '生抽', qty: 3, unit: '汤匙', group: 2),
      ]);

      await tester.pumpWidget(const MaterialApp(home: ShoppingPage()));
      await tester.pump();

      await tester.tap(find.text('主料'));
      await tester.pumpAndSettle();
      expect(
        db.shoppingItems().where((s) => s.sortGroup == 0).every((s) => s.checked),
        isTrue,
      );
      expect(db.shoppingItems().firstWhere((s) => s.sortGroup == 2).checked, isFalse,
          reason: '只动点的那一组');

      await tester.tap(find.text('主料'));
      await tester.pumpAndSettle();
      expect(db.shoppingItems().every((s) => !s.checked), isTrue);
    });

    test('取消勾要把已买记录一起清掉', () {      db.replaceShopping([(name: '生抽', qty: 3, unit: '汤匙', group: 2)]);
      final s = db.shoppingItems().single;
      db.toggleShopping(s.id, true);
      db.toggleShopping(s.id, false);
      expect(db.shoppingItems().single.boughtQty, isNull, reason: '点错了取消，不该留着已买');
    });

    test('撤销替换：整份连勾和已买量原样退回', () {
      db.replaceShopping(
        [
          (name: '猪肋排', qty: 500, unit: '克', group: 0),
          (name: '生抽', qty: 3, unit: '汤匙', group: 2),
        ],
        dishes: [(recipeId: 1, name: '红烧排骨', servings: 2)],
      );
      final before = db.shoppingItems();
      db.toggleShopping(before.firstWhere((s) => s.name == '猪肋排').id, true);
      final snapshot = db.shoppingItems();
      final planBefore = db.shoppingPlan();

      // 骰子整份换掉
      db.replaceShopping(
        [(name: '番茄', qty: 2, unit: '个', group: 1)],
        dishes: [(recipeId: 2, name: '番茄炒蛋', servings: 2)],
      );
      expect(db.shoppingItems().single.name, '番茄');

      db.restoreShopping(snapshot, planBefore);
      final back = db.shoppingItems();
      expect(back.map((s) => s.name).toList()..sort(), ['猪肋排', '生抽']);
      expect(back.firstWhere((s) => s.name == '猪肋排').checked, isTrue);
      expect(back.firstWhere((s) => s.name == '猪肋排').boughtQty, 500);
      expect(db.shoppingPlan().single.name, '红烧排骨');
    });

    test('手动加、改、删单项', () {
      final id = db.addShoppingItem(name: '垃圾袋', group: 3);
      expect(db.shoppingItems().single.name, '垃圾袋');
      expect(db.shoppingItems().single.sortGroup, 3);

      db.updateShoppingItem(id, name: '垃圾袋（大）', qty: 2, unit: '卷');
      final s = db.shoppingItems().single;
      expect(s.name, '垃圾袋（大）');
      expect(s.qty, 2);
      expect(s.unit, '卷');

      db.updateShoppingItem(id, clearQty: true);
      expect(db.shoppingItems().single.qty, isNull);

      db.deleteShoppingItem(id);
      expect(db.shoppingItems(), isEmpty);
    });

    testWidgets('选菜页选一道、改份量、生成清单，分组和数量都对', (tester) async {
      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      _seed(db);

      await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
      await tester.pump();

      // 点卡片选中，再把份量从 2 人份加到 4 人份
      await tester.tap(find.text('红烧排骨'));
      await tester.pump();
      await tester.tap(_byTip('多一人份'));
      await tester.pump();
      await tester.tap(_byTip('多一人份'));
      await tester.pump();
      expect(find.text('4 人份'), findsWidgets);

      await tester.tap(find.text('生成清单'));
      await tester.pumpAndSettle();

      final items = db.shoppingItems();
      final ribs = items.firstWhere((s) => s.name == '猪肋排');
      expect(ribs.qty, 1000, reason: '2 人份 500 克，按 4 人份要翻倍');
      expect(ribs.sortGroup, 0, reason: '猪肋排是主料');
      final soy = items.firstWhere((s) => s.name == '生抽');
      expect(soy.sortGroup, 2, reason: '生抽在调料组，清单要按组摆');
      expect(soy.qty, 6, reason: '生成完会直接进清单页');

      // 清单页顶上能看出这单是哪道菜：收着显示一行菜名，点开是菜名 + 人份
      expect(find.text('本单 1 道 · 共 4 人份'), findsOneWidget);
      expect(find.textContaining('红烧排骨'), findsWidgets);
    });
  });

  group('搜索与标签', () {
    test('用料索引能按用料名找到菜', () async {
      _seed(db);
      final idx = db.ingredientSearchIndex();
      final id = db.allRecipes().single.id;
      expect(idx[id], contains('生抽'));
    });

    testWidgets('搜「生抽」能找到用到生抽的菜，标签也能筛', (tester) async {
      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      _seed(db);
      db.saveRecipe(
        RecipeDraft(
          name: '清炒生菜',
          tags: const ['快手'],
          ingredients: [DraftIngredient(name: '生菜', qty: 1, unit: '颗')],
          steps: [DraftStep(text: '大火快炒')],
        ),
        'qingchaoshengcai',
      );

      await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
      await tester.pump();

      await tester.enterText(find.byType(EditableText), '生抽');
      await tester.pump();
      expect(find.text('红烧排骨'), findsOneWidget);
      expect(find.text('清炒生菜'), findsNothing);

      // 清掉搜索，用标签筛
      await tester.enterText(find.byType(EditableText), '');
      await tester.pump();
      await _pickTag(tester, '快手');
      expect(find.text('清炒生菜'), findsOneWidget);
      expect(find.text('红烧排骨'), findsNothing);
    });

    testWidgets('从选菜页点「搜菜谱」跳过来，旧的搜索词和筛选要清掉', (tester) async {
      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      _seed(db);

      await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
      await tester.pump();

      // 上次挑了个标签、又搜了个搜不到的词，页面会一直记着
      await _pickTag(tester, '硬菜');
      await tester.enterText(find.byType(EditableText), 'kele');
      await tester.pump();
      expect(find.text('没有匹配的菜'), findsOneWidget);

      // 这次从别处点「搜菜谱」跳过来：应该是一张干净的列表
      requestRecipeSearch();
      await tester.pumpAndSettle();
      expect(find.text('红烧排骨'), findsOneWidget);
      expect(find.text('没有匹配的菜'), findsNothing);
      expect(find.text('kele'), findsNothing);
    });
  });
}
