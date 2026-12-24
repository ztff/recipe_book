import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_chips.dart';
import 'package:sqlite3/sqlite3.dart';

/// 1.9.151：收藏 / 想做。
///
/// 两个独立标记：收藏是常做/爱做，想做是待尝试；详情页可直接切换，
/// 列表按标记筛选，老库自动补列，编辑保存不丢标记。
void main() {
  late AppDb db;
  late Directory tmp;

  setUp(() {
    db = AppDb.memory();
    app.appDb = db;
    tmp = Directory.systemTemp.createTempSync('fav_want_');
    appImageDir = tmp;
  });

  tearDown(() {
    db.close();
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  RecipeDraft draft(String name, {int? id}) => RecipeDraft(
    id: id,
    name: name,
    ingredients: [DraftIngredient(name: '盐', qty: 1, unit: '克')],
    steps: [DraftStep(text: '随便炒')],
  );

  test('v4 老库补 favorite / want_to_cook，老数据默认未收藏未想做', () async {
    final dir = Directory.systemTemp.createTempSync('rb_fav_migrate');
    addTearDown(() => dir.deleteSync(recursive: true));

    final raw = sqlite3.open(p.join(dir.path, 'recipe_book.sqlite'));
    raw.execute('''
      CREATE TABLE recipes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        search_key TEXT NOT NULL DEFAULT '',
        description TEXT,
        cuisine TEXT NOT NULL DEFAULT '家常',
        taste TEXT NOT NULL DEFAULT '咸鲜',
        difficulty INTEGER NOT NULL DEFAULT 1,
        minutes INTEGER NOT NULL DEFAULT 30,
        servings INTEGER NOT NULL DEFAULT 2,
        image_path TEXT,
        tips TEXT,
        tags_text TEXT NOT NULL DEFAULT '',
        kind TEXT NOT NULL DEFAULT '',
        cook_count INTEGER NOT NULL DEFAULT 0,
        last_cooked_at INTEGER,
        last_rating INTEGER,
        created_at INTEGER,
        updated_at INTEGER,
        cover_kind TEXT
      )
    ''');
    raw.execute(
      "INSERT INTO recipes (name, search_key, updated_at) VALUES ('老菜', 'lao cai', 100)",
    );
    raw.execute('PRAGMA user_version = 4');
    raw.close();

    final fresh = await AppDb.open(dataDir: dir);
    addTearDown(fresh.closeConnection);

    expect(fresh.dbSchemaVersion, AppDb.schemaVersion);
    final old = fresh.queryRecipes().single;
    expect(old.isFavorite, isFalse);
    expect(old.wantToCook, isFalse);

    fresh.setFavorite(old.id, true);
    fresh.setWantToCook(old.id, true);
    final toggled = fresh.recipeById(old.id)!;
    expect(toggled.isFavorite, isTrue);
    expect(toggled.wantToCook, isTrue);
    expect(
      toggled.updatedAt.millisecondsSinceEpoch,
      100,
      reason: '收藏 / 想做只改标记，不更新时间，不把菜顶到最近更新前面',
    );

    // 编辑保存不重置收藏/想做；正常编辑仍会刷新 updated_at。
    fresh.saveRecipe(draft('老菜改名', id: old.id), 'lao cai');
    final edited = fresh.recipeById(old.id)!;
    expect(edited.name, '老菜改名');
    expect(edited.isFavorite, isTrue);
    expect(edited.wantToCook, isTrue);
    expect(edited.updatedAt.millisecondsSinceEpoch, greaterThan(100));
  });

  test('setFavorite / setWantToCook 相互独立，可取消', () {
    final id = db.saveRecipe(draft('红烧肉'), 'hong shao rou');
    final row0 = db.recipeById(id)!;
    expect(row0.isFavorite, isFalse);
    expect(row0.wantToCook, isFalse);

    db.setFavorite(id, true);
    expect(db.recipeById(id)!.isFavorite, isTrue);
    expect(db.recipeById(id)!.wantToCook, isFalse);

    db.setWantToCook(id, true);
    expect(db.recipeById(id)!.isFavorite, isTrue);
    expect(db.recipeById(id)!.wantToCook, isTrue);

    db.setFavorite(id, false);
    expect(db.recipeById(id)!.isFavorite, isFalse);
    expect(db.recipeById(id)!.wantToCook, isTrue);
  });

  testWidgets('详情页点击收藏 / 想做切换并落库', (tester) async {
    final id = db.saveRecipe(draft('糖醋排骨'), 'tang cu pai gu');
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: RecipeDetailPage(recipeId: id),
      ),
    );
    await tester.pumpAndSettle();

    expect(db.recipeById(id)!.isFavorite, isFalse);
    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(db.recipeById(id)!.isFavorite, isTrue);
    expect(find.text('已收藏'), findsOneWidget);

    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(db.recipeById(id)!.isFavorite, isFalse);

    expect(db.recipeById(id)!.wantToCook, isFalse);
    await tester.tap(find.text('想做'));
    await tester.pumpAndSettle();
    expect(db.recipeById(id)!.wantToCook, isTrue);
    expect(find.text('已标记想做'), findsOneWidget);
    expect(db.recipeById(id)!.isFavorite, isFalse, reason: '想做和收藏互相独立');

    await tester.tap(find.text('想做'));
    await tester.pumpAndSettle();
    expect(db.recipeById(id)!.wantToCook, isFalse);
  });

  testWidgets('列表页按收藏 / 想做筛选，再点取消', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fav = db.saveRecipe(draft('收藏菜'), 'shou cang cai');
    final want = db.saveRecipe(draft('想做菜'), 'xiang zuo cai');
    db.saveRecipe(draft('普通菜'), 'pu tong cai');
    db.setFavorite(fav, true);
    db.setWantToCook(want, true);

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

    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(pill('收藏').selected, isTrue);
    expect(find.text('收藏菜'), findsOneWidget);
    expect(find.text('想做菜'), findsNothing);
    expect(find.text('普通菜'), findsNothing);

    await tester.tap(find.text('想做'));
    await tester.pumpAndSettle();
    expect(pill('想做').selected, isTrue);
    expect(pill('收藏').selected, isFalse);
    expect(find.text('想做菜'), findsOneWidget);
    expect(find.text('收藏菜'), findsNothing);
    expect(find.text('普通菜'), findsNothing);

    await tester.tap(find.text('想做'));
    await tester.pumpAndSettle();
    expect(pill('想做').selected, isFalse);
    expect(pill('全部').selected, isTrue);
    expect(find.text('普通菜'), findsOneWidget);
  });
}
