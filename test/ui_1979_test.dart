import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/recognition_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_surfaces.dart';

/// 1.9.79：识别页三行说明在 135% 下都折成两行，把词拆开。
///
/// 「哪些算调料、没写单位时按什么勺算」折成「…按什么 / 勺算」；
/// 「按当前规则重排已有用料的分组和单位」折成「…分组和单 / 位」——「单位」
/// 被拆到两行；「还没识别过；识别一次后会留档，出问题可导出排查」更长。
/// 折行以后 M3E 把 leading 垂直居中，图标正好落在两行之间，像给第二行配的
/// 项目符号（1.9.75 调序页、1.9.78 烹饪模式同一个形状）。
///
/// 三句都收到 13 个字以内，一行放得下。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1979_');
  });
  setUp(() {
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(const MaterialApp(home: RecognitionSettingsPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  const rows = <(String, String, IconData)>[
    ('识别规则', '哪些算调料、按什么勺算', Icons.rule_outlined),
    ('重新套用规则', '按当前规则重排用料分组', Icons.sync_outlined),
    ('导出识别记录', '识别后留档，可导出排查', Icons.description_outlined),
  ];

  test('三句说明都不超过 13 个字', () {
    for (final r in rows) {
      expect(
        r.$2.runes.length,
        lessThanOrEqualTo(13),
        reason:
            '「${r.$2}」${r.$2.runes.length} 个字，135% 下一行只放得下十来个字，'
            '再多就在词中间折断',
      );
    }
  });

  testWidgets('135% 下三行说明都是单行，图标落在文字块中线', (tester) async {
    await pump(tester);

    for (final r in rows) {
      final titleFinder = find.text(r.$1);
      expect(titleFinder, findsOneWidget, reason: '「${r.$1}」应该在这页上');

      final subFinder = find.text(r.$2);
      expect(subFinder, findsOneWidget, reason: '「${r.$2}」应该在这页上');

      final subSize = tester.getSize(subFinder);
      expect(
        subSize.height,
        lessThan(36),
        reason: '「${r.$2}」渲染成 ${subSize.height} 高，已经折行了',
      );

      final icons = tester
          .widgetList<Icon>(find.byType(Icon))
          .where((i) => i.icon == r.$3)
          .toList();
      expect(icons, hasLength(1), reason: '「${r.$1}」左侧图标应该在');
      final iconCenter = tester.getCenter(find.byWidget(icons.first));
      final mid =
          (tester.getRect(titleFinder).top +
              tester.getRect(subFinder).bottom) /
          2;
      expect(
        (iconCenter.dy - mid).abs(),
        lessThan(8),
        reason:
            '「${r.$1}」的图标中心 ${iconCenter.dy} 与文字块中线 $mid 差 '
            '${(iconCenter.dy - mid).abs().toStringAsFixed(1)}',
      );
    }
  });

  testWidgets('四行都在一张卡里，行间三条线', (tester) async {
    await pump(tester);

    expect(find.byType(AppListTile), findsNWidgets(4));
    // ⚠️ 规格变更（1.9.126 · U21a）：识别页页尾补了一张「识别留档」说明卡，
    // 2 → 3。那张卡不是列表行，所以 AppListTile 仍是 4。
    expect(find.byType(AppCard), findsNWidgets(3));
    expect(find.text('识别留档'), findsOneWidget);
  });
}
