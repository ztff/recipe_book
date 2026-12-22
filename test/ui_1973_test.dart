import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/features/settings/appearance_settings_page.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.73：同一行别说两遍，小字不再有 12。
///
/// 两件事：
/// 1. 外观页「默认排序」把当前值（「最近更新」）写了两遍——副标题一遍、
///    右侧的选择入口一遍。副标题删掉，值只在右侧说一次。
/// 2. 选菜页和「今天吃什么」弹层里，凡是"要读的字"（几分钟、几人份、
///    什么菜系、清单入口的「查看」）原来都跟 bodySmall（12）走，收到 13；
///    只剩标签级的 11.5（菜名旁那个「荤 / 素 / 主食」小签）。
void main() {
  late AppDb db;

  setUpAll(() async {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1973_');
    await ensureSeed(db);
  });
  setUp(() {
    db.clearShopping();
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  List<String> textsOfSize(WidgetTester tester, double size) => [
    for (final t in tester.widgetList<Text>(find.byType(Text)))
      if (t.style?.fontSize == size) t.data ?? '?',
  ];

  // 1.9.132：排序设置只在首页右上角一处，外观页不再重复出现「菜谱列表 → 默认排序」。
  testWidgets('外观页不再有「默认排序」；排序只在菜谱页右上角进', (tester) async {
    await pump(tester, const AppearanceSettingsPage());

    await tester.scrollUntilVisible(find.text('减少视觉效果'), 200);
    await tester.pumpAndSettle();

    expect(find.text('默认排序'), findsNothing);
    expect(find.text('菜谱列表'), findsNothing);
    expect(
      tester.widgetList<Text>(find.byType(Text)).where((t) => t.data == '最近更新'),
      isEmpty,
      reason: '外观页不该再出现排序当前值，免得和右上角排序入口打架',
    );

    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('排序'), findsOneWidget);
  });

  testWidgets('选菜页的「查看」和卡片上的时间、人份都是 13', (tester) async {
    db.addShoppingItem(name: '牛腩', qty: 600, unit: '克', group: 0);
    await pump(tester, const PickTabPage());

    expect(find.text('查看'), findsOneWidget, reason: '有清单时顶部才有这条入口');
    expect(tester.widget<Text>(find.text('查看')).style?.fontSize, 13);

    final meta = tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => (t.data ?? '').contains(' 分钟 · '))
        .toList();
    expect(meta, isNotEmpty);
    for (final t in meta) {
      expect(t.style?.fontSize, 13, reason: '「${t.data}」还是 12');
    }

    // 「2 人份」有两处：卡片上的份量（13）和顶部份量胶囊的标签（M3E
    // AppChoiceChip 写死 labelLarge 14）。这里只要求卡片那一处到 13，
    // 胶囊那处不动——它不是这版要改的东西，但也不许掉回 12 / 11.5。
    final servings = tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => (t.data ?? '').endsWith(' 人份'))
        .toList();
    expect(servings, isNotEmpty);
    for (final t in servings) {
      expect(
        t.style?.fontSize,
        anyOf(13, 14),
        reason: '「${t.data}」还是 12 或 11.5',
      );
    }
    expect(
      servings.where((t) => t.style?.fontSize == 13),
      isNotEmpty,
      reason: '卡片上的份量要落到 13',
    );
  });

  testWidgets('「今天吃什么」弹层里没有 12 号,菜签仍是 11.5', (tester) async {
    await pump(tester, const PickTabPage());
    await tester.tap(find.text('今天吃什么'));
    await tester.pumpAndSettle();

    expect(find.text('就这些'), findsOneWidget);
    expect(find.text('按你的口味随机挑，最近刚做过的不太会重复。'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('按你的口味随机挑，最近刚做过的不太会重复。')).style?.fontSize,
      13,
    );
    expect(textsOfSize(tester, 12), isEmpty, reason: '弹层里还有 12 号的字');

    // 菜名旁边的小签留给 11.5：它是个标签，不是要读的一句话。
    expect(
      textsOfSize(tester, 11.5),
      isNotEmpty,
      reason: '「荤 / 素 / 主食」小签该是 11.5，被一起放大就说明改过头了',
    );
  });

  testWidgets('135% 下弹层的「换一批 / 就这些」留在屏内', (tester) async {
    await pump(tester, const PickTabPage());
    await tester.tap(find.text('今天吃什么'));
    await tester.pumpAndSettle();

    final screen =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    for (final label in const ['换一批', '就这些']) {
      final r = tester.getRect(find.text(label));
      expect(
        r.bottom,
        lessThanOrEqualTo(screen),
        reason: '「$label」被裁在屏幕外了（底边 ${r.bottom} > 屏高 $screen）',
      );
      expect(r.top, greaterThanOrEqualTo(0), reason: '「$label」跑到屏幕上方');
    }
  });
}
