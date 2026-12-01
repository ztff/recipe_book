import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/lan_share.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_surfaces.dart';

/// 1.9.59：附近接收改成默认关，Windows 首次启动不再弹防火墙授权框。
///
/// 起因是重拍桌面截图时先撞见一个「用户账户控制：为了对电脑进行保护，
/// 已经阻止此应用」的框——一个菜谱 App 开口要网络权限。根因不是权限申请写错了，
/// 而是 `lanReceive` 默认开着：启动就 `HttpServer.bind(anyIPv4)` + 占 45455
/// 听广播，Windows 必然要为这个入站端口问一次。
///
/// 这版把默认值翻过来：默认不监听，用户在设置里主动打开才绑端口。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1959_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings();
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  group('默认值', () {
    test('裸构造就是关着的', () {
      expect(const AppSettings().lanReceive, isFalse);
    });

    test('空库里读出来也是关着的', () {
      expect(AppSettings.load(db).lanReceive, isFalse);
    });

    test('老用户存过 1 的仍然是开着——不悄悄改别人的设置', () {
      db.setSetting('lan_receive', '1');
      expect(AppSettings.load(db).lanReceive, isTrue);

      db.setSetting('lan_receive', '0');
      expect(AppSettings.load(db).lanReceive, isFalse);
    });

    test('默认设置下接收端不启动，也就不占端口', () async {
      final s = AppSettings.load(db);
      await LanReceiver.instance.sync(s.lanReceive);
      expect(
        LanReceiver.instance.running,
        isFalse,
        reason: '默认关 = 没有 HttpServer，防火墙不会被问',
      );
      await LanReceiver.instance.stop();
    });
  });

  group('设置页', () {
    testWidgets('默认那行说的是"关着"，并解释什么时候才会问防火墙', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
      await tester.pumpAndSettle();

      expect(find.textContaining('关着'), findsOneWidget);
      expect(
        find.textContaining('防火墙'),
        findsOneWidget,
        reason: '把"什么时候会弹"写清楚，弹的时候就不意外',
      );
      expect(find.textContaining('开着'), findsNothing);
    });

    testWidgets('拨开后换成"开着"那行', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
      await tester.pumpAndSettle();

      // 开关只在 trailing 的 M3ESwitch 上（点整行不翻），它的回调直接连到 onChanged，
      // 这里就把这个回调当成一次"用户拨了开关"。
      final tile = tester.widget<AppSwitchTile>(find.byType(AppSwitchTile));
      tile.onChanged!(true);
      await tester.pumpAndSettle();

      expect(appSettings.value.lanReceive, isTrue);
      expect(find.textContaining('开着'), findsOneWidget);
      expect(find.textContaining('关着'), findsNothing);
    });
  });
}
