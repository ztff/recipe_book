import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.70：已买的那一行，和常驻底栏那个分数。
///
/// 1.9.68 定下「`outline` 只画线、只画图标」，但门禁跑的是**空清单**——
/// 采购清单里"已勾"的行把菜名写在 `outline` 上，一次都没被扫到。深色 135%
/// 下这一行的名字几乎消失，可同一行的份量和铅笔还是正常灰：一半淡一半亮。
///
/// 另一处是同一个分数写两遍：卡片里「清单 2 / 16」、常驻底栏「已买 2 / 16」，
/// 滑到顶部两处同屏，往下滚一个还在、一个没了。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1970_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    bool dark = true,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue =
        dark ? Brightness.dark : Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// 采购清单：两条料，勾掉一条。
  void seedShopping() {
    final bought = db.addShoppingItem(name: '牛腩', qty: 600, unit: '克', group: 0);
    db.addShoppingItem(name: '洋葱', qty: 1, unit: '个', group: 1);
    db.setShoppingChecked([bought], true);
  }

  testWidgets('已勾的行：名字是正常灰 + 删除线，不是描边色', (tester) async {
    seedShopping();
    await pumpPage(tester, const ShoppingPage());
    expect(tester.takeException(), isNull);

    final name = tester.widget<Text>(find.text('牛腩'));
    final scheme = Theme.of(tester.element(find.text('牛腩'))).colorScheme;
    expect(name.style!.color, scheme.onSurfaceVariant,
        reason: '1.9.68 之前这里写的是 scheme.outline，深色下几乎看不见');
    expect(name.style!.decoration, TextDecoration.lineThrough,
        reason: '「买了」这个状态靠删除线说，不靠把字画没');
  });

  testWidgets('采购清单有已勾项时，全页没有 outline 文字（补 1.9.68 的空清单漏洞）',
      (tester) async {
    seedShopping();
    for (final dark in <bool>[false, true]) {
      await pumpPage(tester, const ShoppingPage(), dark: dark);
      final scheme =
          Theme.of(tester.element(find.byType(Scaffold).first)).colorScheme;
      final outline = scheme.outline;
      final bad = <String>[];
      for (final t in tester.widgetList<Text>(find.byType(Text))) {
        final c = t.style?.color;
        if (c == null) continue;
        if (c.r == outline.r && c.g == outline.g && c.b == outline.b) {
          bad.add(t.data ?? '?');
        }
      }
      expect(bad, isEmpty,
          reason: '${dark ? '深色' : '浅色'}下这些文字用了 outline：${bad.join(' | ')}');
    }
  });

  testWidgets('同一个分数只写一遍：卡片里不再有「2 / 16」', (tester) async {
    seedShopping();
    await pumpPage(tester, const ShoppingPage());

    // 底栏是常驻的那个：滚下去也在，所以数字留它。
    expect(find.text('已买 1 / 2'), findsOneWidget);
    expect(find.text('1 / 2'), findsNothing,
        reason: '卡片里的「清单 x / y」和底栏「已买 x / y」是同一个数，写两遍');
  });
}
