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

  testWidgets('虚线框的左边跟菜名的左边在同一条竖线上', (tester) async {
    add('b蒜蓉西兰花');

    await pumpPick(tester);

    final card = tester.getRect(find.byType(AppCard).first);
    final panel = tester.getRect(find.byType(DashedPanel).first);
    final name = tester.getRect(find.text('b蒜蓉西兰花'));

    // 框的左边界 = 卡内边距 + 9，跟文字块的 fromLTRB(9, 7, 9, 6) 同一个数。
    expect(panel.left, moreOrLessEquals(name.left, epsilon: 0.5));
    expect(panel.left, moreOrLessEquals(card.left + 10, epsilon: 0.5));
    // 右边对称收进同样的距离：以前左右都是 6，字只从 9 起，视觉就往左塌。
    expect(
      card.right - panel.right,
      moreOrLessEquals(panel.left - card.left, epsilon: 0.5),
    );
  });

  testWidgets('相机缩到 18，不再跟「还没拍照片」抢重量', (tester) async {
    add('b蒜蓉西兰花');

    await pumpPick(tester);

    final icon = tester.widget<Icon>(
      find.descendant(
        of: find.byType(DashedPanel).first,
        matching: find.byIcon(Icons.photo_camera_outlined),
      ),
    );
    expect(icon.size, 18);
    expect(find.text('还没拍照片'), findsOneWidget);
  });
}
