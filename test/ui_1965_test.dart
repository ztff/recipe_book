import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/features/settings/recognition_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_surfaces.dart';

/// 1.9.65：135% 字号下"接收附近设备"的说明被省略号吃掉半句。
///
/// 起因是 1.9.59 把 `lanReceive` 默认翻成关，为了解释"打开后才弹防火墙"，
/// 在那行的副标题里写了两句共 30 多个字。M3E 的列表项把副标题写死在
/// `maxLines: 2`（`m3e_lists.dart` L517-527），135% 下只放得下十来字，
/// 后半句「系统也只在那一刻问防火墙」直接变成「系统…」。
///
/// 改法：副标题只留"开/关"一句，解释挪到卡片下面单独一行脚注——那里是
/// 整幅宽、可以自然换行，也不再受 2 行限制。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1965_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings();
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    double textScale = 1.35,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const MaterialApp(home: DataSettingsPage()));
    await tester.pumpAndSettle();
  }

  String subtitleOf(WidgetTester tester) {
    final tile = tester.widget<AppSwitchTile>(find.byType(AppSwitchTile));
    final subtitle = tile.subtitle;
    expect(subtitle, isA<Text>(), reason: '副标题现在只是一句短话');
    return (subtitle! as Text).data!;
  }

  testWidgets('关态：副标题只剩一句，端口和防火墙的解释在脚注里', (tester) async {
    await pumpPage(tester);

    final subtitle = subtitleOf(tester);
    expect(subtitle, '关着：收不到别人发来的菜谱');
    expect(subtitle.length, lessThanOrEqualTo(16), reason: '135% 下 2 行只放得下这么多字');
    expect(subtitle.contains('端口'), isFalse, reason: '解释不该挤在这行');

    // 脚注：整幅宽、自带换行，不经过 M3E 的 supportingText。
    expect(find.textContaining('端口'), findsOneWidget);
    expect(find.textContaining('防火墙'), findsOneWidget);

    final subtitleWidth = tester.getSize(find.textContaining('关着')).width;
    final noteWidth = tester.getSize(find.textContaining('端口')).width;
    expect(
      noteWidth,
      greaterThan(subtitleWidth * 1.4),
      reason: '脚注在卡片外，比列内副标题宽得多，才有地方写完整',
    );
  });

  testWidgets('开态：副标题换成开着，脚注改讲本机名、不再提端口', (tester) async {
    await pumpPage(tester);

    final tile = tester.widget<AppSwitchTile>(find.byType(AppSwitchTile));
    tile.onChanged!(true);
    await tester.pumpAndSettle();

    final subtitle = subtitleOf(tester);
    expect(subtitle, '开着：同一 Wi-Fi 下能接收');
    expect(subtitle.length, lessThanOrEqualTo(18));
    expect(find.textContaining('端口'), findsNothing);
    expect(find.textContaining('防火墙'), findsNothing);
  });

  testWidgets('100% 与 135% 下都不出现省略号', (tester) async {
    for (final scale in <double>[1.0, 1.35]) {
      await pumpPage(tester, textScale: scale);
      final rendered = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .toList();
      expect(
        rendered.any((s) => s.contains('…')),
        isFalse,
        reason: '${(scale * 100).round()}% 下不该有任何一行被省略号截掉',
      );
    }
  });

  testWidgets('同一类的第二处：识别页 PaddleOCR 的说明也没被切', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const MaterialApp(home: RecognitionSettingsPage()));
    await tester.pumpAndSettle();

    final tile = tester.widget<AppListTile>(
      find.ancestor(
        of: find.text('本地 PaddleOCR'),
        matching: find.byType(AppListTile),
      ),
    );
    final subtitle = (tile.subtitle! as Text).data!;
    expect(subtitle, 'PP-OCRv4 随包，识别不联网');
    expect(subtitle.length, lessThanOrEqualTo(18), reason: '原来那句 44 字，两行放不下');

    // 原文里的两句都在，只是从副标题挪到了脚注。
    expect(find.textContaining('模型随安装包'), findsOneWidget, reason: '整句只出现一次，在脚注里');
    expect(find.textContaining('长图会先分片'), findsOneWidget);
    expect(find.textContaining('约 10 秒'), findsOneWidget);

    final noteWidth = tester.getSize(find.textContaining('长图会先分片')).width;
    final subtitleWidth = tester.getSize(find.text('PP-OCRv4 随包，识别不联网')).width;
    expect(noteWidth, greaterThan(subtitleWidth));
    expect(
      tester.widgetList<Text>(find.byType(Text)).any((t) => (t.data ?? '').contains('…')),
      isFalse,
    );
  });
}
