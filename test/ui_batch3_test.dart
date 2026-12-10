// 批三 · U16 + 圆角档位清账（1.9.124）。
//
// 测绘结论在 `docs/ui-review-1.9.md` §75，ledger 上那两条都站不住：
//
//   1. U16 不是「卡内 3 条线换 32dp 间距」。第 3 条是底栏顶边，根本不在卡里；
//      而卡高实测 671dp、屏内可用 693dp，三处各换 32dp 间距 = +93dp，
//      会把「调料」最后一行顶出屏幕 —— 勾清单要滚，正好伤到这张卡的用法。
//      所以走零成本那条：组间两条线直接删，高度一点不动，组名靠字色扛分组。
//   2. 圆角不是「四档收三档」。实际五档在用，另有一档 `sheet 28`
//      一整年零引用（底部弹层走的是 card），`bar 36` 是几何值不是档。
//      语义上早就是三族，那刀不该砍 `field 16` —— 它是 §74 刚定的 filled 块圆角。
//
// 这篇守三件事：线没了、字色上来了、死档真的清了。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui_batch3_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings();
  });

  Future<void> pumpShopping(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const ShoppingPage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  void seedThreeGroups() {
    db.replaceShopping([
      (name: '猪肋排', qty: 500, unit: '克', group: 0),
      (name: '生抽', qty: 2, unit: '汤匙', group: 1),
      (name: '盐', qty: 5, unit: '克', group: 2),
    ]);
  }

  testWidgets('三组之间不再有分割线', (tester) async {
    seedThreeGroups();
    await pumpShopping(tester);

    // 三组标题都在，样本有效
    expect(find.text('主料'), findsOneWidget);
    expect(find.text('辅料'), findsOneWidget);
    expect(find.text('调料'), findsOneWidget);

    // 原来三条：本单/清单之间一条 + 组间两条。组间那两条按 1.9.124 批三 U16
    // 删掉（高度扛不住 +93dp），本单/清单那条留着 —— 它分的是两个语义块。
    // 本单为空时菜名区不渲染，但这条线照旧在，所以整页恰好剩一条。
    expect(
      find.byType(M3EDivider),
      findsOneWidget,
      reason: '1.9.124 批三 U16：组间两条线已删，只剩「本单 / 清单」那条',
    );
  });

  testWidgets('组名提到 onSurface，比勾完的条目重一档', (tester) async {
    seedThreeGroups();
    await pumpShopping(tester);

    final scheme = buildTheme(Brightness.dark).colorScheme;
    for (final name in ['主料', '辅料', '调料']) {
      final title = tester.widget<Text>(find.text(name));
      expect(
        title.style?.color,
        scheme.onSurface,
        reason:
            '线删了之后组名要自己扛住分组，不能和勾完条目的 '
            'onSurfaceVariant 同色（1.7.42 那个「一片糊」）',
      );
    }
    expect(scheme.onSurface, isNot(scheme.onSurfaceVariant));
  });

  test('圆角仍是三族五个值，sheet 死档已清', () {
    expect(AppRadius.control, 12);
    expect(AppRadius.field, 16, reason: '§74 刚定的 filled 块圆角，不并回 12');
    expect(AppRadius.card, 20);
    expect(AppRadius.pill, 999);
    expect(AppRadius.bar, 36, reason: '底栏内容高 72 的一半，几何值不是档');

    final src = File('lib/core/design_tokens.dart').readAsStringSync();
    expect(
      src.contains('double sheet'),
      isFalse,
      reason: '1.9.124 批三：sheet 28 零引用，已删',
    );
  });
}
