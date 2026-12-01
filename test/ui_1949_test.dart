import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/main.dart' as app;

/// 1.9.49：详情页没图时，标题下面就有一个能点的「补一张封面」。
///
/// 1.9.48 把动作放进了「封面缺失」那个诊断页，但用户平时不会去那儿——
/// 他是在打开一道菜、发现没图的时候想补。详情页什么都不给，等于又让人
/// 去走「编辑 → 点封面」那条老路。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1949_');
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

  testWidgets('没封面：标题下有「补一张封面」', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final r = add('葱油拌面');

    await tester.pumpWidget(
      MaterialApp(home: RecipeDetailPage(recipeId: r.id)),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('补一张封面'), findsOneWidget);
  });

  testWidgets('有封面：这枚按钮不出现，别每次开菜谱都多一行', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final r = add('葱油拌面', cover: 'a.png');

    await tester.pumpWidget(
      MaterialApp(home: RecipeDetailPage(recipeId: r.id)),
    );
    await tester.pumpAndSettle();

    expect(find.text('补一张封面'), findsNothing);
  });

  testWidgets('路径还在、文件没了：也算没图，按钮要出现', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final r = add('葱油拌面', broken: 'gone.jpg');

    await tester.pumpWidget(
      MaterialApp(home: RecipeDetailPage(recipeId: r.id)),
    );
    await tester.pumpAndSettle();

    expect(find.text('补一张封面'), findsOneWidget);
  });

  testWidgets('点它弹选图，且没有「移除图片」', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final r = add('葱油拌面');

    await tester.pumpWidget(
      MaterialApp(home: RecipeDetailPage(recipeId: r.id)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('补一张封面'));
    await tester.pumpAndSettle();

    expect(find.text('从相册/文件选'), findsOneWidget);
    expect(find.text('移除图片'), findsNothing);
  });

  testWidgets('补上之后重开这一页：按钮退场', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final r = add('葱油拌面');

    await tester.pumpWidget(
      MaterialApp(home: RecipeDetailPage(recipeId: r.id)),
    );
    await tester.pumpAndSettle();
    expect(find.text('补一张封面'), findsOneWidget);

    // 等价于「补一张」走完落库那一步
    db.setRecipeCover(r.id, writeTestCover('fixed.png'));

    await tester.pumpWidget(
      MaterialApp(
        home: RecipeDetailPage(key: const ValueKey('again'), recipeId: r.id),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('补一张封面'), findsNothing);
  });
}
