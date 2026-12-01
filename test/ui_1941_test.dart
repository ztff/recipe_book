import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/recipe_card.dart';

/// 1.9.41 的两条结构优化（原 1.9.5 排期）。
///
/// 3.1 两排胶囊收成一排：标签搬进搜索框右侧的漏斗弹层；
/// 3.2 卡片上的「做过 N 次」补上「多久没做」。
void main() {
  RecipeDraft draft(String name, {String? image, List<String> tags = const []}) =>
      RecipeDraft(
        name: name,
        tags: tags,
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '做')],
        imagePath: image,
      );

  group('相对日期', () {
    test('今天 / 昨天 / N 天前 / N 个月前 / N 年前', () {
      final now = DateTime.now();
      expect(agoLabel(now), '今天');
      expect(agoLabel(now.subtract(const Duration(days: 1))), '昨天');
      // 用「今天减 N 天」而不是 now 减 N×24h：按自然日算，跨零点不会差一天
      String daysAgo(int d) => agoLabel(
            DateTime(now.year, now.month, now.day).subtract(Duration(days: d)),
          );
      expect(daysAgo(3), '3 天前');
      expect(daysAgo(29), '29 天前');
      expect(daysAgo(31), '1 个月前');
      expect(daysAgo(400), '1 年前');
    });
  });

  testWidgets('首页只剩一排胶囊，标签在漏斗弹层里', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    appImageDir = Directory.systemTemp.createTempSync('ui1941_tags_');
    db.saveRecipe(draft('红烧排骨', image: writeTestCover('a.png'), tags: const ['硬菜']), '');

    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();

    // 首页上不再有标签胶囊：标签只在弹层里出现
    expect(find.text('#硬菜'), findsNothing, reason: '标签不再占首页第二排');

    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pumpAndSettle();
    expect(find.text('按标签筛选'), findsOneWidget);
    expect(find.text('#硬菜'), findsOneWidget);

    // 点一下：标签生效，弹层不关，下面那排补一颗回执胶囊
    await tester.tap(find.text('#硬菜'));
    await tester.pumpAndSettle();
    expect(find.text('#硬菜'), findsWidgets, reason: '弹层里仍选中');

    // 关掉弹层，回执胶囊还在，点它撤掉筛选
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('#硬菜'), findsOneWidget);
    await tester.tap(find.text('#硬菜'));
    await tester.pumpAndSettle();
    expect(find.text('#硬菜'), findsNothing);
  });

  testWidgets('做过的卡片写「做过 N 次 · 今天」', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final now = DateTime.now();
    RecipeRow row({required int cooks, DateTime? last, required String tags}) =>
        RecipeRow(
          id: 1,
          name: '番茄牛腩汤',
          searchKey: 'fanqieniunantang',
          description: null,
          cuisine: '家常',
          taste: '咸鲜',
          difficulty: 1,
          minutes: 40,
          servings: 2,
          imagePath: writeTestCover('cover.png'),
          tips: null,
          tagsText: tags,
          cookCount: cooks,
          lastCookedAt: last,
          lastRating: null,
          createdAt: now,
          updatedAt: now,
        );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecipeCard(
            recipe: row(cooks: 1, last: now, tags: '硬菜'),
            onTap: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('做过 1 次 · 今天'),
      findsOneWidget,
      reason: '次数和"多久没做"挤在同一颗胶囊里，卡片仍只有三行',
    );

    // 没做过的卡：胶囊回到第一个标签，不出现"0 次"
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecipeCard(
            recipe: row(cooks: 0, tags: '硬菜'),
            onTap: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('硬菜'), findsOneWidget);
    expect(find.textContaining('做过'), findsNothing);
  });
}
