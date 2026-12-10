import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/features/settings/appearance_settings_page.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.67：一行只有一档字号。
///
/// 同一套"设置行"在 App 里有两套画法：
/// - 二级页走 `M3EListItem`（标题 16 / 说明 14）
/// - 设置首页和外观页有几行是自己拼的 `Row`
///
/// 后者一直小一档：设置首页 15 / 13（还加了 w500），外观页说明 12。
/// 从设置首页点进二级页，同一件事的字会"长"一号；同一张卡片里上下两行说明
/// 也会差两档。这一版把自拼行读齐到列表行的 16 / 14。
void main() {
  setUpAll(() async {
    app.appDb = AppDb.memory();
    await ensureSeed(app.appDb);
    appImageDir = Directory.systemTemp.createTempSync('ui1967_');
  });
  setUp(() {
    appSettings.value = const AppSettings().copyWith(
      textScale: 1.35,
      themeMode: AppThemeMode.light,
    );
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    double textScale = 1.35,
    bool dark = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    tester.platformDispatcher.platformBrightnessTestValue =
        dark ? Brightness.dark : Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  TextStyle styleOf(WidgetTester tester, String text) {
    final t = tester.widget<Text>(find.text(text));
    return t.style ?? const TextStyle();
  }

  /// M3E 列表行的标题/说明字号，从主题里取，作为"标准那一档"。
  (double, double) listRowSizes(WidgetTester tester) {
    final type = appTypeScale;
    return (type.bodyLarge.fontSize!, type.bodyMedium.fontSize!);
  }

  testWidgets('设置首页：行标题/说明与二级页列表行同档（16 / 14）', (tester) async {
    await pumpPage(tester, const SettingsPage());

    final (headline, supporting) = listRowSizes(tester);
    expect(headline, 16);
    expect(supporting, 14);

    final title = styleOf(tester, '外观与列表');
    // 1.9.119：副标题去掉了「默认排序」四个字（135% 下整串塞不进一行，
    // 尾巴被省略号吃掉）。字号档位没动，这条测试要钉的还是 16 / 14。
    final subtitle = styleOf(tester, '浅色 · 字号 135% · 最近更新');
    expect(title.fontSize, headline);
    expect(title.fontWeight, isNot(FontWeight.w500));
    expect(subtitle.fontSize, supporting);
  });

  testWidgets('设置首页：说明与二级页的行说明同色（onSurfaceVariant）', (tester) async {
    await pumpPage(tester, const SettingsPage());
    final subtitle = styleOf(tester, '顺序：菜谱 · 选菜 · 统计 · 设置');
    final scheme = Theme.of(tester.element(find.text('顺序：菜谱 · 选菜 · 统计 · 设置')))
        .colorScheme;
    expect(subtitle.color, scheme.onSurfaceVariant);
  });

  testWidgets('外观页：减少视觉效果那行，说明也是 14', (tester) async {
    await pumpPage(tester, const AppearanceSettingsPage());

    final title = styleOf(tester, '减少视觉效果');
    final subtitle = styleOf(tester, '老机器可关掉毛玻璃');
    final (headline, supporting) = listRowSizes(tester);
    expect(title.fontSize, headline);
    expect(subtitle.fontSize, supporting);

    final scheme = Theme.of(
      tester.element(find.text('老机器可关掉毛玻璃')),
    ).colorScheme;
    expect(subtitle.color, scheme.onSurfaceVariant);
  });

  testWidgets('外观页：字号行标题与下面几行同档', (tester) async {
    await pumpPage(tester, const AppearanceSettingsPage());
    // 1.9.77 起标题只写「字号」，值挪到行尾的 trailing（原来拼成「字号  135%」）。
    final scaleTitle = styleOf(tester, '字号');
    final blurTitle = styleOf(tester, '减少视觉效果');
    expect(scaleTitle.fontSize, blurTitle.fontSize);
    expect(scaleTitle.fontSize, 16);
  });

  for (final dark in <bool>[false, true]) {
    testWidgets('135% ${dark ? '深色' : '浅色'}：设置首页与外观页不溢出', (tester) async {
      await pumpPage(tester, const SettingsPage(), dark: dark);
      expect(tester.takeException(), isNull);

      await pumpPage(tester, const AppearanceSettingsPage(), dark: dark);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('135%：设置首页的字号行距不塌（无布局异常）', (tester) async {
    await pumpPage(tester, const SettingsPage());
    expect(tester.takeException(), isNull);
    // 行高下限 56，135% 下标题 16、说明 14 都在一行内，行高只会更高不会挤。
    final rows = find.text('外观与列表');
    expect(tester.getSize(rows).height, greaterThanOrEqualTo(20));
  });

  testWidgets('数据与备份页：列表行标题仍是 16（对照）', (tester) async {
    await pumpPage(tester, const DataSettingsPage());
    final title = styleOf(tester, '导出整库备份');
    expect(title.fontSize, 16);
  });
}
