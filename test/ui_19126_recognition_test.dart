// 1.9.126 · U21a：识别页下半屏 55% 是空的（取证 `07-识别.png`）。
//
// 补的三句话全部落在代码事实上，不是凑数：
//   - `OcrRawStore.keep = 200`，只留最近 200 份，单份约 10 KB；
//   - 导出走 `OcrRawStore.latest()`，拿到的是**最近一次**那份 JSON；
//   - 「重新套用规则」除了重排用料，还会 `normalizeStepText()`。
//
// 第三条顺手修掉一处误导：原来有留档时副标题写「最近 192 次识别的原始行」，
// 可按钮只导出最近一份——看着像能把 192 份都导出来。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/recognition_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui21a_');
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
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(const MaterialApp(home: RecognitionSettingsPage()));
    await tester.pump();
  }

  testWidgets('页尾补了「识别留档」，三句事实都在', (tester) async {
    await pump(tester);

    expect(find.text('识别留档'), findsOneWidget);
    expect(
      find.textContaining('只留最近 200 份'),
      findsOneWidget,
      reason: '留档上限是 OcrRawStore.keep 写死的 200，得说出来',
    );
    expect(
      find.textContaining('最近一次那份 JSON'),
      findsOneWidget,
      reason: '导出拿的是 latest()，不是全部——这句不说就是误导',
    );
  });

  testWidgets('没有留档时不提「N 份」，也不假装能导出历史', (tester) async {
    await pump(tester);

    expect(find.text('识别后留档，可导出排查'), findsOneWidget);
    expect(
      find.textContaining('次识别的原始行'),
      findsNothing,
      reason: '这句只导出最新一份，旧文案像在说可以把历史都导出来',
    );
  });

  testWidgets('「重新套用规则」的确认框说明了步骤也会被归一化', (tester) async {
    await pump(tester);

    await tester.tap(find.text('重新套用规则'));
    await tester.pumpAndSettle();

    expect(find.text('重新套用识别规则？'), findsOneWidget);
    expect(
      find.textContaining('步骤文本'),
      findsOneWidget,
      reason: 'reapplyIngredientRules 之后还调了 normalizeStepText，得先讲清',
    );
  });
}
