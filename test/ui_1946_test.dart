import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/test_cover.dart';

import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/image_store.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/dashed_panel.dart';
import 'package:recipe_book/widgets/recipe_card.dart';
import 'package:recipe_book/widgets/today_card.dart';

/// 1.9.46：**文件名还在、图没了**。
///
/// 恢复备份、清缓存、换机、孤儿清理误伤，都会留下这种记录：`imagePath` 有值，
/// 文件不在。1.9.45 及以前只判字符串非空，于是列表仍给它一张 300dp 大图卡
/// （图区一块灰底 + 碗）、今日卡白字压浅灰、详情页头图同款灰块。
/// 这一版把所有判定收进 `hasCoverImage()`，四个界面各留一条断言。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1946_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings(defaultSort: 'name');
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  /// 存一道菜，`cover` 给了就真写一张图；`broken` 给一个只存在字符串里的文件名。
  RecipeRow add(String name, {String? cover, String? broken}) {
    final id = db.saveRecipe(
      RecipeDraft(
        name: name,
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '随便做')],
        imagePath: broken ?? (cover == null ? null : writeTestCover(cover)),
      ),
      '',
    );
    return db.queryRecipes().firstWhere((r) => r.id == id);
  }

  test('hasCoverImage：字符串非空不等于有封面，得看文件在不在', () {
    expect(hasCoverImage(null), isFalse);
    expect(hasCoverImage(''), isFalse);
    expect(hasCoverImage('gone.jpg'), isFalse, reason: '路径还在、文件没了——这正是最难看的那一档');
    final name = writeTestCover('ok.png');
    expect(hasCoverImage(name), isTrue);
  });

  testWidgets('列表：图没了就别再占一张大图卡，退成清单行', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    for (final n in ['a可乐鸡翅', 'b蒜蓉西兰花', 'c红烧排骨']) {
      add(n, broken: 'gone.jpg');
    }

    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();

    expect(
      find.byType(RecipeCard),
      findsNothing,
      reason: '一张图都读不出来的时候，首页不该还立着 300dp 的灰图块',
    );
    expect(
      find.byType(RecipeListRow),
      findsWidgets,
      reason: '没有封面 → 走清单行（1.9.44 的版式）',
    );
  });

  testWidgets('今日卡：图没了走纸面版，不画灰底、不写白字', (tester) async {
    final r = add('a可乐鸡翅', broken: 'gone.jpg');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 350,
            child: TodayCard(recipe: r, reason: '还没做过', onOpen: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('今天做'), findsOneWidget);
    expect(find.byType(Image), findsNothing, reason: '读不出来的图和没有图，在同一条分支里');
    final name = tester.widget<Text>(find.text('a可乐鸡翅'));
    expect(
      name.style?.color,
      isNot(const Color(0xFFFFFFFF)),
      reason: '白字必须跟图走：图没了还写白字，就是一块灰蒙蒙的坏图',
    );
  });

  testWidgets('详情页：图没了头图让位给标题，不留一块灰色占位', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final r = add('a可乐鸡翅', broken: 'gone.jpg');

    await tester.pumpWidget(
      MaterialApp(home: RecipeDetailPage(recipeId: r.id)),
    );
    await tester.pumpAndSettle();

    expect(find.text('a可乐鸡翅'), findsWidgets);
    expect(
      find.byType(Image),
      findsNothing,
      reason: '头图区拿到 null 就不该再解一张不存在的文件',
    );
  });

  testWidgets('选菜网格：图没了当空位处理，走首字色卡', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    add('a可乐鸡翅', broken: 'gone.jpg');

    await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
    await tester.pumpAndSettle();

    // ⚠️ 规格变更（1.9.126 U20j）：见 `ui_1945` 同一条。缺图和"从没拍过"
    // 现在走同一条色卡路径（`hasCoverImage` 先判存在，判不住才落 errorBuilder），
    // 不再有虚线框和「还没拍照片」。
    expect(find.byType(DashedPanel), findsNothing);
    expect(find.text('还没拍照片'), findsNothing);
    expect(find.text('a'), findsOneWidget, reason: '首字取菜名第一个字（测试数据带 a/b 排序前缀）');
    expect(find.byType(Image), findsNothing, reason: '网格格子里也别去解缺文件');
  });
}
