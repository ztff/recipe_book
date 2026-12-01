import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/features/settings/missing_covers_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/recipe_card.dart';

/// 1.9.48：名单里的「修」从三步缩到一步。
///
/// 1.9.47 把名单摆出来了，但补图还得「点开这道菜 → 铅笔 → 点封面」。
/// 一页存在的意义就是顺手修掉，多两步就不顺手。这一版在行尾给一枚「补一张」，
/// 直接选图 → 裁 16:9 → 写回封面（走和编辑页同一条 cover_pick 链）。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1948_');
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

  test('setRecipeCover 只换封面字段，别的不动', () {
    final r = add('葱油拌面', broken: 'gone.jpg');
    expect(db.queryMissingCoverRecipes().length, 1);

    final fresh = writeTestCover('fixed.png');
    db.setRecipeCover(r.id, fresh);

    final after = db.queryRecipes().firstWhere((x) => x.id == r.id);
    expect(after.imagePath, fresh);
    expect(after.name, '葱油拌面', reason: '只改封面，菜名不该被顺带改写');
    final detail = db.detail(r.id)!;
    expect(detail.ingredients.length, 1,
        reason: '用料不该被重写（这就是不走 saveRecipe 的原因）');
    expect(detail.steps.length, 1);
    expect(db.queryMissingCoverRecipes(), isEmpty, reason: '补上了就该退出名单');
  });

  testWidgets('行尾是「补一张」，不再是那枚没热区的淡相机', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    add('b图丢了', broken: 'gone.jpg');

    await tester.pumpWidget(const MaterialApp(home: MissingCoversPage()));
    await tester.pumpAndSettle();

    final row = find.byType(RecipeListRow);
    expect(row, findsOneWidget);
    expect(find.text('补一张'), findsOneWidget);
    expect(
      find.descendant(
        of: row,
        matching: find.byIcon(Icons.photo_camera_outlined),
      ),
      findsNothing,
      reason: '这一页缺的是已知读不出来的图，行尾该给能点的动作，不是提示',
    );
  });

  testWidgets('点「补一张」弹选图，且不出现「移除图片」', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    add('b图丢了', broken: 'gone.jpg');

    await tester.pumpWidget(const MaterialApp(home: MissingCoversPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('补一张'));
    await tester.pumpAndSettle();

    expect(find.text('从相册/文件选'), findsOneWidget);
    expect(
      find.text('移除图片'),
      findsNothing,
      reason: '本来就没有封面，给「移除」只让人多点一次',
    );
  });

  testWidgets('补上之后设置页的入口跟着消失', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final r = add('b图丢了', broken: 'gone.jpg');

    await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
    await tester.pumpAndSettle();
    expect(find.text('有 1 道菜的封面图找不到了'), findsOneWidget);

    // 等价于用户在「封面缺失」页补完图：写库 + 回设置页重算
    db.setRecipeCover(r.id, writeTestCover('fixed.png'));
    await tester.pumpWidget(
      const MaterialApp(home: DataSettingsPage(key: ValueKey('again'))),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('封面图找不到了'),
      findsNothing,
      reason: '名单空了入口就该退场，不留一条永远显示 0 的卡',
    );
  });
}
