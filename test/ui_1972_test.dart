import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.72：整组可点，得看得出来。
///
/// 采购清单的组标题（「主料 2/4」）点一下会勾满整组，但这一行长得跟普通小标题
/// 一样，除了读屏没人知道能点。这版在行尾补一个 13 号的小字动作：「全勾」/「取消」。
/// 顺手把这一页剩下的 12 号（收起、菜名预览、人份、组计数）统一到 13——
/// 全 App 的字号表里没有 12 这一档。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1972_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(const MaterialApp(home: ShoppingPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// 主料两条（勾一条）、辅料一条。
  void seed() {
    final a = db.addShoppingItem(name: '牛腩', qty: 600, unit: '克', group: 0);
    db.addShoppingItem(name: '洋葱', qty: 2, unit: '个', group: 0);
    db.addShoppingItem(name: '姜', qty: 4, unit: '片', group: 1);
    db.setShoppingChecked([a], true);
  }

  bool checkedOf(String name) =>
      db.shoppingItems().firstWhere((s) => s.name == name).checked;

  testWidgets('组标题行尾有「全选」，点一下整组勾上，再点变「全不选」', (tester) async {
    seed();
    await pumpPage(tester);

    // ⚠️ 规格变更（1.9.126 U20m）：行尾动作从「全勾 / 取消」改成「全选 / 全不选」。
    // 「取消」在一张全是勾选行的话单上读起来像"放弃这次编辑"，「全勾」更是个
    // 方言词；两个动词必须是同一对才好认。
    // 两组都没勾满，「全选」各一个。
    expect(find.text('全选'), findsNWidgets(2));
    expect(checkedOf('洋葱'), isFalse);

    await tester.tap(find.text('全选').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(checkedOf('牛腩'), isTrue);
    expect(checkedOf('洋葱'), isTrue, reason: '点「全选」要把这一组勾满');

    // 勾满的那组，行尾文案变成「全不选」，旁边的 check_circle 也出来了。
    expect(find.text('全不选'), findsOneWidget);

    await tester.tap(find.text('全不选'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(checkedOf('牛腩'), isFalse);
    expect(checkedOf('洋葱'), isFalse);
  });

  testWidgets('这一页没有 12 号的字（字号表里没有这一档）', (tester) async {
    seed();
    await pumpPage(tester);
    final bad = <String>[];
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      if (t.style?.fontSize == 12) bad.add(t.data ?? '?');
    }
    expect(bad, isEmpty, reason: '还在用 12 号：${bad.join(' | ')}');
  });

  testWidgets('小字动作和组名只差一档（14 / 13）', (tester) async {
    seed();
    await pumpPage(tester);
    expect(tester.widget<Text>(find.text('主料')).style?.fontSize, 14);
    expect(tester.widget<Text>(find.text('全选').first).style?.fontSize, 13);
    expect(tester.widget<Text>(find.text('1/2')).style?.fontSize, 13);
  });
}
