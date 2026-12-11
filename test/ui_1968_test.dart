import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/features/settings/about_settings_page.dart';
import 'package:recipe_book/features/settings/appearance_settings_page.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/features/stats/stats_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.68：outline 不再写字（第二批）。
///
/// 1.9.66 只清了设置页的三处说明，主流程还留着十来处把正文写在 `outline` 上：
/// 选菜页那排胶囊的行首标签「按 / 排序」、采购清单的组计数「2 / 4」、
/// 编辑页的类型判定说明、关于页的两条路径……深色 135% 下这几处几乎读不到。
///
/// 规矩：**`outline` 只画线、只画图标**，文字最淡到 `onSurfaceVariant`；
/// 唯一例外是真·禁用态（`enabled ? onSurface : outline`，见 app_selects）。
void main() {
  setUpAll(() async {
    app.appDb = AppDb.memory();
    await ensureSeed(app.appDb);
    appImageDir = Directory.systemTemp.createTempSync('ui1968_');
  });
  setUp(() {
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
    tester.platformDispatcher.platformBrightnessTestValue = dark
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// 页面里所有 `Text` 的显式颜色，都不该等于 scheme.outline。
  void expectNoOutlineText(WidgetTester tester, String where) {
    final scheme = Theme.of(tester.element(find.byType(Scaffold).first))
        .colorScheme;
    final outline = scheme.outline;
    final texts = tester.widgetList<Text>(find.byType(Text));
    final bad = <String>[];
    for (final t in texts) {
      final c = t.style?.color;
      if (c == null) continue;
      if (c.r == outline.r && c.g == outline.g && c.b == outline.b) {
        bad.add(t.data ?? (t.textSpan?.toPlainText() ?? '?'));
      }
    }
    expect(bad, isEmpty, reason: where + ' 里有文字用了 outline：' + bad.join(' | '));
  }

  testWidgets('浅色 + 深色：五个主流程页没有 outline 文字', (tester) async {
    final pages = <String, Widget>{
      '设置首页': const SettingsPage(),
      '外观与列表': const AppearanceSettingsPage(),
      '数据与备份': const DataSettingsPage(),
      '选菜': const PickTabPage(),
      '统计': const StatsPage(),
      '采购清单': const ShoppingPage(),
      '编辑菜谱': const RecipeEditPage(recipeId: 1),
      '关于': const AboutSettingsPage(),
    };
    for (final dark in <bool>[false, true]) {
      for (final e in pages.entries) {
        await pumpPage(tester, e.value, dark: dark);
        expectNoOutlineText(tester, '${e.key}${dark ? '（深色）' : '（浅色）'}');
      }
    }
  });

  testWidgets('编辑页的类型行：开关副标题写自动判定结果（14 / onSurfaceVariant）', (tester) async {
    await pumpPage(tester, const RecipeEditPage(recipeId: 1));
    // ⚠️ 规格变更（1.9.126 U20g）：以前「自动 / 荤 / 素 / 主食」四段同权并列，
    // 说明用一行 AppNote（13）。现在拆成「自动判定」开关 + 条件三档，说明并入
    // 开关副标题——副标题归 M3E 列表统一给（bodyMedium 14 / onSurfaceVariant），
    // 手写 13 会被它覆盖，所以这里按 14 认。
    final text = find.textContaining('按菜名和用料猜');
    expect(text, findsOneWidget);
    final style = tester.widget<Text>(text).style!;
    expect(style.fontSize, 14);
    final scheme = Theme.of(tester.element(text)).colorScheme;
    expect(style.color, scheme.onSurfaceVariant);
    // 开关本体也在，说明是挂在它下面的。
    expect(find.text('自动判定'), findsOneWidget);
  });

  testWidgets('选菜页行首标签「排序」用 onSurfaceVariant', (tester) async {
    await pumpPage(tester, const PickTabPage());
    // 1.9.114：份量那排的行首标签已去掉（「6 人份」会被顶出屏外），
    // 这一排不需要标签；只剩排序这排有。
    expect(find.text('份量'), findsNothing);
    expect(find.text('按'), findsNothing);
    final scheme = Theme.of(tester.element(find.text('排序'))).colorScheme;
    expect(
      tester.widget<Text>(find.text('排序')).style!.color,
      scheme.onSurfaceVariant,
    );
  });

  test('源码里不再有单行写法的 outline 文字', () {
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final pattern in <String>[
        'copyWith(color: scheme.outline)',
        'copyWith(color: Theme.of(context).colorScheme.outline)',
        'TextStyle(color: scheme.outline)',
      ]) {
        if (src.contains(pattern)) hits.add(f.path + ' → ' + pattern);
      }
    }
    expect(hits, isEmpty, reason: '这些地方还在拿 outline 写字：\n' + hits.join('\n'));
  });
}
