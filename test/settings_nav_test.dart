import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/main.dart' as app;

void main() {
  late Directory tmp;

  setUpAll(() {
    app.appDb = AppDb.memory();
    tmp = Directory.systemTemp.createTempSync('settings_nav_');
    appImageDir = Directory(p.join(tmp.path, 'images'))..createSync(recursive: true);
  });

  tearDownAll(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('设置首页只放分组入口，点进去才看到具体项', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('烹饪模式'), findsOneWidget);
    expect(find.text('数据与备份'), findsOneWidget);
    expect(find.text('识别'), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);

    // 细分项不该再挤在首页上，否则又变成一屏拉不完
    expect(find.text('主题色'), findsNothing);
    expect(find.text('字号  100%'), findsNothing);
    expect(find.text('默认排序'), findsNothing);

    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();

    expect(find.text('主题色'), findsOneWidget);
    // 1.9.132：列表默认排序已从外观页删掉（和首页右上角排序重复）
    expect(find.text('默认排序'), findsNothing);
  });

  testWidgets('关于页能打开，带更新入口', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();

    expect(find.text('获取更新'), findsOneWidget);
    expect(find.textContaining('本地优先'), findsOneWidget);
    expect(find.textContaining('只有你主动使用链接导入'), findsOneWidget);
    expect(find.textContaining('完全离线'), findsNothing);
  });

  testWidgets('烹饪模式二级页能改开关', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();

    await tester.tap(find.text('烹饪模式'));
    await tester.pumpAndSettle();

    expect(find.text('保持屏幕常亮'), findsOneWidget);
    expect(find.text('计时到点响提示音'), findsOneWidget);

    await tester.tap(find.text('计时到点响提示音'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('二级页顶栏有返回键，能退回上一页；首页顶栏不该有', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();

    // M3E 的顶栏不会自己补返回键，首页没有上一页，也就不该出现
    expect(find.byIcon(Icons.arrow_back), findsNothing);

    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    // 退回设置首页：二级页里的内容没了，分组入口还在
    expect(find.text('主题色'), findsNothing);
    expect(find.text('外观'), findsOneWidget);
  });
}
