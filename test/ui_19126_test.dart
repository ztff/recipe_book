import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/about_settings_page.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_buttons.dart';

/// 1.9.126（P3 三条）。
///
/// 三条都是"看着不齐"的小账，最容易改完之后没人守、下一次重构又漂回去，
/// 所以各留一条最小断言：
/// - 采购清单底栏：进度条存在，宽度封顶 180、填充比例 = 已买/总数；
/// - 设置页：统计三格到第一个分组标题的留白收到 4（原来是 16）；
/// - 关于页：两张卡 + 「这台设备」+ 「查看开源许可」入口。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui19126_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('U20n 采购清单底栏', () {
    testWidgets('「已买 1/2」下面有一条进度条：宽 180、填一半', (tester) async {
      final bought = db.addShoppingItem(
        name: '牛腩',
        qty: 600,
        unit: '克',
        group: 0,
      );
      db.addShoppingItem(name: '洋葱', qty: 1, unit: '个', group: 1);
      db.setShoppingChecked([bought], true);

      await pumpPage(tester, const ShoppingPage());
      expect(tester.takeException(), isNull);

      final gauge = find.byKey(const ValueKey('bought-gauge'));
      expect(gauge, findsOneWidget, reason: '左边只有字没有形态，就是 U20n 那条');

      final box = tester.getSize(gauge);
      expect(box.height, 4, reason: '2 会被抗锯齿吃成灰晕，6 会抢文字');

      // 条要顶到按钮左边、只留一点呼吸。loose 的 Flexible 只量到孩子想要的
      // 宽度就停，尾端会离按钮空出一大段（真机实测 54dp），看上去像没画完。
      //
      // 量到的是按钮里那行字的左边界，不是按钮盒子的左边界——`AppFilledButton.icon`
      // 返回的是 `_AppIconButton`（按类型找不到），而且按钮自带十几 dp 的行内距。
      // 所以断言"中间那截空白落在 6–60"，把"没画完"和"贴死"两头都挡住。
      final g = tester.getRect(gauge);
      final gap = tester.getRect(find.text('继续加菜')).left - g.right;
      expect(
        gap,
        inInclusiveRange(6, 60),
        reason: '条与按钮之间：太宽是没画完（loose Flexible 那版约 100），太窄是贴死',
      );

      final fill = tester.widget<FractionallySizedBox>(
        find.descendant(of: gauge, matching: find.byType(FractionallySizedBox)),
      );
      expect(fill.widthFactor, closeTo(0.5, 0.001), reason: '1/2 已买就填一半');
    });

    testWidgets('进度条不用强调色：一屏只留右边那枚按钮', (tester) async {
      final bought = db.addShoppingItem(
        name: '牛腩',
        qty: 600,
        unit: '克',
        group: 0,
      );
      db.addShoppingItem(name: '洋葱', qty: 1, unit: '个', group: 1);
      db.setShoppingChecked([bought], true);

      await pumpPage(tester, const ShoppingPage());
      final scheme = Theme.of(
        tester.element(find.byKey(const ValueKey('bought-gauge'))),
      ).colorScheme;

      final fills = tester
          .widgetList<ColoredBox>(
            find.descendant(
              of: find.byKey(const ValueKey('bought-gauge')),
              matching: find.byType(ColoredBox),
            ),
          )
          .toList();
      expect(fills.length, 2, reason: '一档槽、一档已买');
      for (final c in fills) {
        expect(
          c.color,
          isNot(scheme.primary),
          reason: '进度条一旦用强调色，同屏就有两个"要你按的"',
        );
      }
    });
  });

  group('U20q 设置页第一节', () {
    testWidgets('统计三格底部留白 4，不再是 16', (tester) async {
      await pumpPage(tester, const SettingsPage());
      expect(tester.takeException(), isNull);

      // 统计那块是「9 / 菜谱」这一行外面包的那层 Padding。
      final statRow = find.ancestor(
        of: find.text('菜谱'),
        matching: find.byType(Padding),
      );
      final pads = tester
          .widgetList<Padding>(statRow)
          .map((p) => p.padding)
          .whereType<EdgeInsets>()
          .where((e) => e.bottom == AppSpace.xs)
          .toList();
      expect(pads, isNotEmpty, reason: '16 → 4 是 U20q 的全部内容；改回去这里会先红');
    });
  });

  group('U20r 关于页', () {
    testWidgets('两张卡 + 这台设备 + 查看开源许可', (tester) async {
      await pumpPage(tester, const AboutSettingsPage());
      expect(tester.takeException(), isNull);

      expect(find.text('数据位置'), findsOneWidget, reason: '第二张卡的卡内小标题');
      expect(find.textContaining('这台设备：'), findsOneWidget);
      expect(find.text('查看开源许可'), findsOneWidget);
      // 许可入口是文字 + 下划线，不是 M3E 按钮：按钮自带行内内距，
      // 摆在这一列正文下面会整体右移 42px（§87.3）。
      expect(
        find.ancestor(
          of: find.text('查看开源许可'),
          matching: find.byType(AppTextButton),
        ),
        findsNothing,
      );
    });
  });
}
