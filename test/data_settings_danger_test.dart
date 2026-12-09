// 1.9.111 = B31 + B32：数据与备份页的两处可辨识性问题。
//
// 巡检时想点「封面体检」，坐标估偏落在「清空全部数据」那一行上，直接弹出了
// 删库确认框。查下来两件事：
//   1. 清空行和上面四行长在同一张卡里，只把标题字改成 scheme.error，
//      深色主题下那点红和米白在 135% 字号、低亮度里几乎分不出来；
//   2. dump 语义树，整页只剩「清空全部数据」「接收附近设备」两个节点，
//      备份/导出/导入/恢复/体检五行对读屏是空的。
//
// 这里钉：清空行单独成卡（有描边、底色不是普通卡），五行都有语义标签。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_surfaces.dart';

void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('data_danger_');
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
    await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('清空那一行单独一张卡，带描边、底色不是普通卡', (tester) async {
    await pump(tester);

    final cards = tester
        .widgetList<AppCard>(
          find.ancestor(
            of: find.text('清空全部数据'),
            matching: find.byType(AppCard),
          ),
        )
        .toList();
    expect(cards, hasLength(1), reason: '清空行应该只属于一张卡');

    final danger = cards.single;
    final scheme = buildTheme(Brightness.dark).colorScheme;
    expect(
      danger.color,
      isNot(scheme.surfaceContainerLow),
      reason: '危险卡不能和上面那张普通卡同色',
    );
    expect(danger.border, isNotNull, reason: '要有描边，扫一眼就能圈出这一块');

    // 它不该和「备份到 Download」同卡
    final sameCard = tester
        .widgetList<AppCard>(
          find.ancestor(
            of: find.text('备份到 Download'),
            matching: find.byType(AppCard),
          ),
        )
        .toList();
    expect(sameCard, isNot(contains(danger)), reason: '清空不能再和备份挤一张卡');
  });

  testWidgets('清空那行自己写着「不可撤销」', (tester) async {
    await pump(tester);
    expect(find.text('不可撤销，图片文件一起删'), findsOneWidget);
  });

  testWidgets('五个操作都有语义标签，读屏读得出来', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);

    const labels = <String>[
      '备份到 Download',
      '导出整库备份',
      '从备份导入',
      '恢复示例菜谱',
      '清空全部数据',
      '封面体检',
    ];
    for (final l in labels) {
      expect(
        find.bySemanticsLabel(RegExp(RegExp.escape(l))),
        findsWidgets,
        reason: '「$l」在语义树里是空的，TalkBack 点不到',
      );
    }
    handle.dispose();
  });
}
