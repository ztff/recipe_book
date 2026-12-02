import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.82：一份进度，全站长同一个样子。
///
/// 同一个「已完成 / 总数」原来有四种写法：清单卡片里 `2/4`、常驻底栏
/// `已买 2 / 16`、选菜页胶囊 `清单 2 / 16`、封面体检 `正在看 3 / 5`。
/// 135% 下带空格那版还要多占两个字符宽，数字一上三位就换行。
///
/// 统一成不带空格的 `2/6`：数字和斜杠当一件事读，斜杠不占词距。
void main() {
  late AppDb db;

  setUpAll(() async {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1982_');
    await ensureSeed(db);
  });
  setUp(() {
    db.wipeAll();
    db.addShoppingItem(name: '小葱', qty: 8, unit: '根', group: 2);
    db.addShoppingItem(name: '生抽', qty: 3, unit: '汤匙', group: 2);
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pump(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// 屏幕上任何一处「x / y」都算没统一（只认带空格的斜杠）。
  void expectNoSpacedSlash(WidgetTester tester, String page) {
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      final s = t.data;
      if (s == null) continue;
      expect(
        RegExp(r'\d\s+/\s+\d').hasMatch(s),
        isFalse,
        reason: '$page 上「$s」还是带空格的写法',
      );
    }
  }

  testWidgets('采购清单：底栏是「已买 0/2」，页面上一处「 / 」都没有', (tester) async {
    await pump(tester, const ShoppingPage());
    expect(tester.takeException(), isNull);

    expect(find.text('已买 0/2'), findsOneWidget);
    expect(find.text('已买 0 / 2'), findsNothing);
    expectNoSpacedSlash(tester, '采购清单');
  });

  testWidgets('选菜页：胶囊写「清单 0/2」', (tester) async {
    await pump(tester, const PickTabPage());
    expect(tester.takeException(), isNull);

    expect(find.text('清单 0/2'), findsOneWidget);
    expectNoSpacedSlash(tester, '选菜');
  });
}
