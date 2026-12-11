import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/test_cover.dart';

import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/app_surfaces.dart';
import 'package:recipe_book/widgets/dashed_panel.dart';

/// 1.9.50：选菜网格里的空位跟文字对齐。
///
/// 1.9.45 把无图格从"米色块"改成虚线框，但框比菜名往里收 3dp：
/// 一列格子看下来，空着的那些"框"和"字"是两条竖线，像临时贴上去的。
/// 这版把虚线的边距收到文字块的左内距（9dp），清掉那条 3dp 的差；
/// 相机也从 20 缩到 18，别跟下面那行小字抢重量。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1950_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings(defaultSort: 'name');
  });
  tearDownAll(() => appSettings.value = const AppSettings());

  void add(String name, {String? cover}) {
    db.saveRecipe(
      RecipeDraft(
        name: name,
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '随便做')],
      ),
      cover == null ? '' : writeTestCover(cover),
    );
  }

  Future<void> pumpPick(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
    await tester.pumpAndSettle();
  }

  testWidgets('无图格是整格色卡：不再往里收框，菜名仍从卡内 9 起', (tester) async {
    add('b蒜蓉西兰花');

    await pumpPick(tester);

    final card = tester.getRect(find.byType(AppCard).first);
    final name = tester.getRect(find.text('b蒜蓉西兰花'));

    // ⚠️ 规格变更（1.9.126 U20j）：1.9.50 那条「框的左边界跟菜名一条竖线」
    // 已经不成立了——框没了。色卡是铺满整格的封面，菜名下面是独立的文字块，
    // 这条只留文字块自己的左内距（fromLTRB(9, 7, 9, 6)，外加卡片 1dp 描边）。
    expect(find.byType(DashedPanel), findsNothing, reason: '色卡铺满整格，不再有内缩的框');
    expect(name.left, moreOrLessEquals(card.left + 10, epsilon: 0.5));
  });

  testWidgets('相机角标缩到 15，只当记号', (tester) async {
    add('b蒜蓉西兰花');

    await pumpPick(tester);

    // ⚠️ 规格变更（1.9.126 U20j）：1.9.45 的 18 号相机是跟「还没拍照片」那行
    // 字配平的。现在没有那行字了，相机只剩「这格缺图」一个记号，缩到 15。
    final icon = tester.widget<Icon>(
      find.byIcon(Icons.photo_camera_outlined).first,
    );
    expect(icon.size, 15);
    expect(find.text('还没拍照片'), findsNothing);
  });
}
