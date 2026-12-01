import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/features/settings/missing_covers_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/recipe_card.dart';

/// 1.9.47：图没了这件事要能被看见、能被修。
///
/// 1.9.46 让界面优雅降级，但代价是它安静了——用户只看到"这道菜没图"，
/// 不知道图是丢的，也不知道能补。这一版在设置里留一个入口，只在名单非空时出现。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1947_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings(defaultSort: 'name');
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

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

  test('名单只收「路径非空但文件读不出来」的，三种状态分清楚', () {
    add('a真图', cover: 'a.png');
    add('b没图');
    final gone = add('c图丢了', broken: 'gone.jpg');

    final rows = db.queryMissingCoverRecipes();
    expect(rows.length, 1, reason: '有图的、本来就没图的都不该进名单');
    expect(rows.single.id, gone.id);
  });

  testWidgets('设置页：没有缺失就不露入口，有缺失才出现且带数量', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    add('a真图', cover: 'a.png');

    await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('封面图找不到了'),
      findsNothing,
      reason: '没这回事的时候不该摆一个诊断入口吓人',
    );

    // 再把图删掉（恢复备份丢图 / 清缓存都会这样），入口就该露出来
    add('b图丢了', broken: 'gone.jpg');
    // 换 key 起一个新的 State：名单在 initState 里算
    await tester.pumpWidget(
      const MaterialApp(home: DataSettingsPage(key: ValueKey('again'))),
    );
    await tester.pumpAndSettle();

    expect(find.text('有 1 道菜的封面图找不到了'), findsOneWidget);
  });

  testWidgets('点进去能看到是哪道菜，再点能到详情页', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final r = add('b图丢了', broken: 'gone.jpg');

    await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('有 1 道菜的封面图找不到了'));
    await tester.pumpAndSettle();

    expect(find.byType(MissingCoversPage), findsOneWidget);
    expect(find.textContaining('记录、用料和步骤都还在'), findsOneWidget);
    expect(find.byType(RecipeListRow), findsOneWidget);
    expect(find.text('b图丢了'), findsOneWidget);

    await tester.tap(find.byType(RecipeListRow));
    await tester.pumpAndSettle();
    expect(find.byType(RecipeDetailPage), findsOneWidget);
    expect(find.text('b图丢了'), findsWidgets);

    // 返回后名单重算：这道菜还在名单里（图仍缺），页面不该崩也不该空
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    expect(find.byType(MissingCoversPage), findsOneWidget);
    expect(find.byType(RecipeListRow), findsOneWidget);
    expect(r.id, isPositive);
  });

  testWidgets('名单空了就说没有了，不留一张空卡', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: MissingCoversPage()));
    await tester.pumpAndSettle();

    expect(find.text('封面都在，不用管它'), findsOneWidget);
    expect(find.byType(RecipeListRow), findsNothing);
  });
}
