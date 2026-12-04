// 1.9.89 = B1：搜不到设备时，"去打开接收"要有一条真能点的路。
//
// 这一版最容易写坏的是**别骗人**：按钮叫「去打开接收」，打开的却是本机的
// 接收开关，而本机开了并不会让对面那台出现。所以这里钉三件事：
//   1. 本机接收关着才给按钮，开了就不给，话也跟着换；
//   2. 按钮只在有回调时出现（不画一颗按不动的）；
//   3. 跳过去要真能把开关点亮，并且滚到那张卡，不是停在页面顶上。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/db_holder.dart';
import 'package:recipe_book/features/recipes/lan_share_sheet.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

Widget _host(Widget child, {double scale = 1}) {
  return MaterialApp(
    theme: buildTheme(Brightness.dark),
    builder: (context, c) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: c!,
    ),
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(20), child: child),
    ),
  );
}

void main() {
  group('LanEmptyBlock', () {
    testWidgets('本机接收关着：给一颗「去打开接收」和一句"反过来"', (tester) async {
      var opened = 0;
      var retried = 0;
      await tester.pumpWidget(
        _host(
          LanEmptyBlock(
            onRetry: () => retried++,
            lanReceive: false,
            onOpenReceive: () => opened++,
          ),
        ),
      );
      expect(find.text('去打开接收'), findsOneWidget);
      expect(find.text('重新找'), findsOneWidget);
      expect(find.textContaining('反过来'), findsOneWidget);

      await tester.tap(find.text('去打开接收'));
      await tester.pump();
      expect(opened, 1);
      expect(retried, 0);

      await tester.tap(find.text('重新找'));
      await tester.pump();
      expect(retried, 1);
    });

    testWidgets('本机已经在接收：不给按钮，话说成"问题在对面"', (tester) async {
      await tester.pumpWidget(
        _host(
          LanEmptyBlock(
            onRetry: () {},
            lanReceive: true,
            onOpenReceive: () {},
          ),
        ),
      );
      expect(find.text('去打开接收'), findsNothing);
      expect(find.textContaining('已经在接收'), findsOneWidget);
      expect(find.textContaining('反过来'), findsNothing);
      // 四条排查一条都不能少
      expect(find.textContaining('同一个 Wi-Fi'), findsOneWidget);
      expect(find.textContaining('Windows 防火墙'), findsOneWidget);
    });

    testWidgets('没给回调就不画按钮，也不说"已经在接收"', (tester) async {
      await tester.pumpWidget(
        _host(LanEmptyBlock(onRetry: () {}, lanReceive: false)),
      );
      expect(find.text('去打开接收'), findsNothing);
      expect(
        find.textContaining('已经在接收'),
        findsNothing,
        reason: '这台其实没开，不能把话说反',
      );
      expect(find.textContaining('两边都可以开'), findsOneWidget);
    });

    testWidgets('135% 下两枚按钮都完整、不溢出', (tester) async {
      await tester.pumpWidget(
        _host(
          LanEmptyBlock(
            onRetry: () {},
            lanReceive: false,
            onOpenReceive: () {},
          ),
          scale: 1.35,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('去打开接收'), findsOneWidget);
      expect(find.text('重新找'), findsOneWidget);
      final a = tester.getRect(find.text('去打开接收'));
      final b = tester.getRect(find.text('重新找'));
      // 换行了也不许叠在一起
      final overlap = a.intersect(b);
      expect(overlap.width <= 0 || overlap.height <= 0, isTrue);
    });
  });

  group('DataSettingsPage(openLanReceive: true)', () {
    late AppDb db;

    setUpAll(() {
      db = AppDb.memory();
      app.appDb = db;
      appImageDir = Directory.systemTemp.createTempSync('ui1989_');
    });
    setUp(() {
      db.wipeAll();
      appSettings.value = const AppSettings();
    });
    tearDownAll(() {
      appSettings.value = const AppSettings();
    });

    testWidgets('开关被点亮，并且滚到了那张卡', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: DataSettingsPage(openLanReceive: true)),
      );
      await tester.pumpAndSettle();

      expect(appSettings.value.lanReceive, isTrue, reason: '点的是"去打开接收"，就要真开');

      final row = tester.getRect(find.text('接收附近设备发来的菜谱'));
      expect(
        row.top < 2400 / 2.625 && row.bottom > 0,
        isTrue,
        reason: '不滚过去的话，这张卡在页面下半截，用户还得自己翻',
      );
      expect(find.textContaining('开着：同一 Wi-Fi 下能接收'), findsOneWidget);
    });

    testWidgets('本来就在接收：不重复打开，只提示一句', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      appSettings.value = const AppSettings(lanReceive: true);

      await tester.pumpWidget(
        const MaterialApp(home: DataSettingsPage(openLanReceive: true)),
      );
      await tester.pumpAndSettle();
      expect(appSettings.value.lanReceive, isTrue);
      expect(find.text('这台已经在接收了'), findsOneWidget);
    });

    testWidgets('从设置页正常进来（默认参数）什么都不做', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
      await tester.pumpAndSettle();
      expect(
        appSettings.value.lanReceive,
        isFalse,
        reason: '默认进这一页不该偷偷开端口',
      );
    });
  });
}
