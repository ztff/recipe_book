import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/appearance_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_surfaces.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 1.9.77：「字号」「减少视觉效果」两行换回列表项。
///
/// 这两行从 1.7.42 起就是手拼的（图标 + 文字 + 开关），原因写在当时的注释里：
/// M3E 的列表项静止时也铺一层自己的面色，套在 AppCard 里就是一块异色面板。
/// 查下来那层底只在 `M3EListStyle.segmented` 下画（`m3e_list_row_surface.dart`
/// 的 `restingContainer()`），而 1.8.7 已经在 theme 里把列表项统一设成
/// `standard`——手拼的理由早就没了。所以这版不给 AppListTile 加开关，
/// 只把两行换回来，再用测试守住「列表项不自带底」这条前提。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1977_');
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
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        builder: (context, child) => M3ETheme(
          data: buildExpressiveTheme(Brightness.dark),
          child: child!,
        ),
        home: const AppearanceSettingsPage(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('字号与减少视觉效果两行都是列表项，不再是手拼的行', (tester) async {
    await pump(tester);

    // 卡片里五行列表项：字号、纯黑背景、半透毛玻璃、减少视觉效果、默认排序。
    //
    // 1.9.120 从三行变五行（U19a / U19d 加了两项效果开关）。这里原来写死
    // `findsNWidgets(3)`，加行就红——**守的内容没变**（"这几行都归列表项管"），
    // 变的是行数，所以改成下界而不是把数字从 3 改到 5 了事：
    // 以后再加效果开关，这条不该再红一次。
    expect(find.byType(M3EListItem), findsAtLeastNWidgets(5));

    expect(
      find.widgetWithText(AppListTile, '字号'),
      findsOneWidget,
      reason: '字号那行要被列表项接管，才有 16 / 14 的排版和内边距',
    );
    expect(
      find.widgetWithText(AppSwitchTile, '减少视觉效果'),
      findsOneWidget,
      reason: '减少视觉效果那行要回到带开关的列表项',
    );
    // 1.9.120 新增的两行同样是列表项，不是手拼的。
    expect(find.widgetWithText(AppSwitchTile, '纯黑背景'), findsOneWidget);
    expect(find.widgetWithText(AppSwitchTile, '半透毛玻璃'), findsOneWidget);
    expect(find.byIcon(Icons.format_size), findsOneWidget);
    expect(find.byIcon(Icons.blur_on), findsOneWidget);
    // 值挪到行尾：标题只说「字号」，数字像「默认排序 → 最近更新」那样靠右。
    expect(
      find.descendant(
        of: find.widgetWithText(AppListTile, '字号'),
        matching: find.text('135%'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('列表项在主题里是 standard：静止不铺自己的底', (tester) async {
    await pump(tester);

    final data = M3ETheme.of(
      tester.element(find.byType(AppearanceSettingsPage)),
    );
    expect(
      data.listTheme.item.style,
      M3EListStyle.standard,
      reason:
          'segmented 会在卡片里铺一块异色面板（1.7.42 的原始问题）。'
          '哪天主题改回 segmented，这两行和统计页「最常做」都会重新长出面板。',
    );
  });

  testWidgets('字号那行的标题是 16 号，说明是 14 号', (tester) async {
    await pump(tester);

    final title = tester.widget<Text>(find.text('字号'));
    expect(title.style?.fontSize, 16, reason: '列表项的 headline 是 16 号');

    final sub = tester.widget<Text>(find.text('老机器可关掉毛玻璃'));
    expect(sub.style?.fontSize, 14, reason: '列表项的 supportingText 是 14 号');

    final value = tester.widget<Text>(find.text('135%'));
    expect(value.style?.fontSize, 14, reason: '行尾的值与「最近更新」同档');
  });

  testWidgets('减少视觉效果那一行的开关还能开关', (tester) async {
    await pump(tester);
    expect(appSettings.value.reduceEffects, isFalse);

    // 1.9.120：这一页现在有三枚开关（纯黑背景、半透毛玻璃、减少视觉效果），
    // 裸 `find.byType(M3ESwitch)` 会撞上 "too many elements"。
    // 守的还是「这一行的开关点得动」，只是要把范围收到那一行里。
    //
    // 1.9.125：这一页又长出三行（模糊强度滑块、液态玻璃、悬浮底栏），
    // 「减少视觉效果」落到首屏之外，直接 tap 会打在屏幕外（实测 Offset y=937.5
    // 对 872.7 高的树，点击直接落空、状态没变）。先滚进来再点。
    final reduceSwitch = find.descendant(
      of: find.widgetWithText(AppSwitchTile, '减少视觉效果'),
      matching: find.byType(M3ESwitch),
    );
    await tester.scrollUntilVisible(
      find.widgetWithText(AppSwitchTile, '减少视觉效果'),
      200,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(reduceSwitch);
    await tester.pumpAndSettle();
    await tester.tap(reduceSwitch);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(appSettings.value.reduceEffects, isTrue);
  });

  testWidgets('新加的两枚效果开关也点得动（U19a / U19d）', (tester) async {
    await pump(tester);
    expect(appSettings.value.pureBlack, isFalse);
    expect(appSettings.value.frostedGlass, isFalse);

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(AppSwitchTile, '纯黑背景'),
        matching: find.byType(M3ESwitch),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(appSettings.value.pureBlack, isTrue);

    await tester.tap(
      find.descendant(
        of: find.widgetWithText(AppSwitchTile, '半透毛玻璃'),
        matching: find.byType(M3ESwitch),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(appSettings.value.frostedGlass, isTrue);

    // 复原：这个文件共享同一个全局 appSettings，别把状态漏给后面的用例。
    updateSettings(
      appSettings.value.copyWith(pureBlack: false, frostedGlass: false),
    );
  });
}
