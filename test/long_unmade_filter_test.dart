import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_chips.dart';
import 'package:recipe_book/widgets/today_card.dart';

/// 1.9.151：按「多久没做」筛选 / 排序。
///
/// - 「一个月没做」胶囊：从没做过，或距上次做满 30 个自然日；和菜系 / 用时 /
///   标签 / 收藏 / 想做一样是「且」关系，选中时今日卡让位。
/// - 「最久没做」排序：从没做过排最前，其余按上次做的时间从旧到新。
/// - 只复用 `lastCookedAt`，不改表结构、不动 schema。
void main() {
  late AppDb db;
  late Directory tmp;

  setUp(() {
    db = AppDb.memory();
    app.appDb = db;
    appSettings.value = const AppSettings(defaultSort: 'name');
    tmp = Directory.systemTemp.createTempSync('stale_filter_');
    appImageDir = tmp;
  });

  tearDown(() {
    appSettings.value = const AppSettings();
    db.close();
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  RecipeDraft draft(String name) => RecipeDraft(
    name: name,
    ingredients: [DraftIngredient(name: '盐', qty: 1, unit: '克')],
    steps: [DraftStep(text: '随便炒')],
  );

  int seed(String name, {DateTime? lastCooked}) {
    final id = db.saveRecipe(draft(name), '');
    if (lastCooked != null) {
      db.raw.execute(
        'UPDATE recipes SET last_cooked_at = ?, cook_count = 1 WHERE id = ?',
        [lastCooked.millisecondsSinceEpoch, id],
      );
    }
    return id;
  }

  DateTime today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  DateTime daysAgo(int days) =>
      today().subtract(Duration(days: days)).add(const Duration(hours: 12));

  test('isRecipeStale：从没做过算久未做；按自然日满 30 天，不按 24 小时', () {
    final never = db.recipeById(seed('没做过'))!;
    expect(isRecipeStale(never, now: DateTime(2026, 12, 24, 9)), isTrue);

    final edge = db.recipeById(
      seed('差一天', lastCooked: DateTime(2026, 11, 25, 1, 0)),
    )!;
    expect(
      isRecipeStale(edge, now: DateTime(2026, 12, 24, 23, 59)),
      isFalse,
      reason: '11-25 到 12-24 只差 29 个自然日，哪怕过了 29 天 22 小时也不算',
    );

    final full = db.recipeById(
      seed('满月', lastCooked: DateTime(2026, 11, 24, 23, 30)),
    )!;
    expect(
      isRecipeStale(full, now: DateTime(2026, 12, 24, 0, 5)),
      isTrue,
      reason: '11-24 到 12-24 满 30 个自然日，和卡片写「30 天前」同一口径',
    );

    final recent = db.recipeById(
      seed('刚做过', lastCooked: DateTime(2026, 12, 20, 12)),
    )!;
    expect(isRecipeStale(recent, now: DateTime(2026, 12, 24, 9)), isFalse);
    expect(kStaleDays, 30);
  });

  test('compareOldestCooked：没做过最前，其余旧的在前，并列按 id', () {
    final recent = db.recipeById(seed('新', lastCooked: DateTime(2026, 12, 20)))!;
    final old = db.recipeById(seed('旧', lastCooked: DateTime(2026, 10, 1)))!;
    final never1 = db.recipeById(seed('没做过甲'))!;
    final never2 = db.recipeById(seed('没做过乙'))!;
    final mid = db.recipeById(seed('中', lastCooked: DateTime(2026, 11, 1)))!;

    final rows = [recent, never2, mid, old, never1]..sort(compareOldestCooked);
    expect(rows.map((r) => r.name).toList(), ['没做过甲', '没做过乙', '旧', '中', '新']);
  });

  testWidgets('列表页「一个月没做」筛选：没做过和满 30 天留下，最近的隐藏', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    seed('从来没做');
    seed('四十五天前', lastCooked: daysAgo(45));
    seed('正好三十天', lastCooked: daysAgo(30));
    seed('五天前', lastCooked: daysAgo(5));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const RecipeListPage(),
      ),
    );
    await tester.pumpAndSettle();

    AppPill pill(String label) => tester.widget<AppPill>(
      find.byWidgetPredicate((w) => w is AppPill && w.label == label),
    );

    await tester.tap(find.text('一个月没做'));
    await tester.pumpAndSettle();

    expect(pill('一个月没做').selected, isTrue);
    expect(pill('全部').selected, isFalse);
    expect(find.text('从来没做'), findsOneWidget);
    expect(find.text('四十五天前'), findsOneWidget);
    expect(find.text('正好三十天'), findsOneWidget);
    expect(find.text('五天前'), findsNothing);
    expect(
      find.byType(TodayCard),
      findsNothing,
      reason: '筛选条件生效时今日卡让位，免得推荐的菜不在结果里',
    );

    await tester.tap(find.text('一个月没做'));
    await tester.pumpAndSettle();
    expect(pill('一个月没做').selected, isFalse);
    expect(pill('全部').selected, isTrue);
    expect(find.text('五天前'), findsOneWidget);
  });

  testWidgets('排序菜单选「最久没做」：写回默认排序，顺序为没做过→最旧→较旧', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    seed('五天前', lastCooked: daysAgo(5));
    seed('四十五天前', lastCooked: daysAgo(45));
    seed('从来没做');
    seed('正好三十天', lastCooked: daysAgo(30));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const RecipeListPage(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.sort));
    await tester.pumpAndSettle();
    expect(find.text('最久没做'), findsOneWidget);
    await tester.tap(find.text('最久没做'));
    await tester.pumpAndSettle();

    expect(
      appSettings.value.defaultSort,
      'stale',
      reason: '列表手选排序要写回默认排序，重启后仍是「最久没做」',
    );

    // 再叠一层「一个月没做」，让今日卡退场，列表顺序就是纯排序结果。
    await tester.tap(find.text('一个月没做'));
    await tester.pumpAndSettle();

    expect(find.text('五天前'), findsNothing);
    double y(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(y('从来没做'), lessThan(y('四十五天前')));
    expect(y('四十五天前'), lessThan(y('正好三十天')));
  });
}