import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/ingredient_rules_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:recipe_book/widgets/app_surfaces.dart';

/// 1.9.76：两块"全 App 都改了、这里漏了"的地方。
///
/// 1. 采购清单的勾选框勾上之后是焦糖色——1.9.61 定过"选中=墨、焦糖只给要你按的
///    那一个"，整页最后一块焦糖就在这里，还跟底部的「继续加菜」抢眼。
/// 2. 识别规则页是设置里唯一没分组的：二十来行直接摊在页面底色上，行间没有线；
///    搜不到时的空态还写在 `outline` 上（1.9.68 明令 outline 只画线只画图标）。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1976_');
  });
  setUp(() {
    db.wipeAll();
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

  testWidgets('勾上的勾选框走墨色，不再用焦糖', (tester) async {
    final a = db.addShoppingItem(name: '牛腩', qty: 600, unit: '克', group: 0);
    db.addShoppingItem(name: '细面条', qty: 200, unit: '克', group: 0);
    db.setShoppingChecked([a], true);

    await pump(tester, const ShoppingPage());

    final scheme = Theme.of(tester.element(find.text('牛腩'))).colorScheme;

    final boxes = tester
        .widgetList<M3ECheckbox>(find.byType(M3ECheckbox))
        .toList();
    expect(boxes, hasLength(2));

    final checked = boxes.firstWhere((b) => b.value == true);
    expect(
      checked.checkedChild,
      isA<DecoratedBox>(),
      reason: '勾上那一态应该由我们自己的盒子画，而不是 M3E 的 primary 填充',
    );
    final box = checked.checkedChild! as DecoratedBox;
    final color = (box.decoration as BoxDecoration).color;
    expect(color, scheme.onSurface, reason: '选中=墨');
    expect(color, isNot(scheme.primary), reason: '焦糖不留给"已经买完"这件事');

    // 未勾的那条不受影响：M3E 只在 value 为真时用 checkedChild
    final unchecked = boxes.firstWhere((b) => b.value == false);
    expect(find.text('细面条'), findsOneWidget);
    expect(unchecked.value, isFalse);
  });

  testWidgets('识别规则页的行放进一张卡片，行间有分隔线', (tester) async {
    await pump(tester, const IngredientRulesPage());

    expect(find.byType(AppCard), findsWidgets, reason: '这页原来是裸列表，没有卡片');
    expect(find.byType(M3EDivider), findsWidgets, reason: '二十来行之间要有线');

    // ⚠️ 规格变更（1.9.126 U20s）：水那十条（水/开水/清水/热水/温水/凉水/
    // 冰水/冷水/纯净水/自来水）以前和其余规则一样平铺，一页里十条几乎同名的
    // 词把真正的规则压掉了。现在折成一组，默认收起，总共只出一行。
    expect(find.text('水'), findsOneWidget, reason: '水组要有一行自己的标题');
    expect(find.text('冰水'), findsNothing, reason: '默认收起，不占版面');

    await tester.tap(find.text('水'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('冰水'), findsOneWidget, reason: '展开后十条都在');
  });

  testWidgets('识别规则页的文字不写在 outline 上', (tester) async {
    await pump(tester, const IngredientRulesPage());

    final scheme = Theme.of(tester.element(find.text('水'))).colorScheme;
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      expect(
        t.style?.color,
        isNot(scheme.outline),
        reason: '「${t.data ?? '?'}」写在 outline 上；outline 只画线、只画图标',
      );
    }
  });

  testWidgets('搜不到时，空态是 15 / 13 实色，不是 outline 小字', (tester) async {
    await pump(tester, const IngredientRulesPage());

    // 搜一个一定不存在的名字，走空态
    await tester.enterText(find.byType(EditableText), 'zzzzzz');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final scheme = Theme.of(tester.element(find.text('没有匹配的规则'))).colorScheme;
    final title = tester.widget<Text>(find.text('没有匹配的规则'));
    expect(title.style?.fontSize, 15);
    expect(title.style?.color, scheme.onSurface);

    final line = tester
        .widgetList<Text>(find.byType(Text))
        .firstWhere((t) => (t.data ?? '').startsWith('换个词'));
    expect(line.style?.fontSize, 13);
    expect(line.style?.color, scheme.onSurfaceVariant);
  });
}
