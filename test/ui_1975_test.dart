import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/backup.dart';
import 'package:recipe_book/core/nav_pages.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/features/settings/nav_order_settings_page.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.75：两处"同一件事两套写法"。
///
/// 1. 底部导航栏调序页：每行右边有两个 48 点的箭头，135% 下留给说明的宽度只
///    够十来字，「菜谱列表、搜索、记一道新菜」断成「记一 / 道新菜」。M3E 的行
///    把左侧图标垂直居中，图标正好落在第二行旁边，看着像项目符号；箭头也沉到
///    两行之间。说明收到一行，图标和箭头才回到文字块的中线。
/// 2. 设置首页「数据与备份」那行还写全日期（2026-12-01 18:20），二级页同一件事
///    已经用短日期（12-01 18:20），两页说法统一。
void main() {
  late AppDb db;

  setUpAll(() async {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1975_');
    await ensureSeed(db);
  });
  setUp(() {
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

  test('四条说明都短到一行放得下', () {
    for (final p in NavPage.values) {
      final hint = navPageHint(p);
      expect(
        hint.runes.length,
        lessThanOrEqualTo(9),
        reason:
            '「$hint」${hint.runes.length} 个字，135% 下那行只剩二十来字宽，'
            '再多就会在短语中间折断',
      );
    }
  });

  testWidgets('135% 下调序页每行说明都是单行，图标不被挤到第二行', (tester) async {
    await pump(tester, const NavOrderSettingsPage());

    for (final p in NavPage.values) {
      final hintFinder = find.text(navPageHint(p));
      expect(hintFinder, findsOneWidget, reason: '「${navPageHint(p)}」应该在这页上');

      final hintSize = tester.getSize(hintFinder);
      // 135% 下 14 号字单行约 26–28 逻辑像素，两行会到 50 以上
      expect(
        hintSize.height,
        lessThan(36),
        reason: '「${navPageHint(p)}」渲染成 ${hintSize.height} 高，已经折行了',
      );

      // 左侧图标应该跟「标题 + 说明」这条文字块同一中线，
      // 而不是掉到第二行旁边当项目符号
      final icons = tester
          .widgetList<Icon>(find.byType(Icon))
          .where((i) => i.icon == navPageIcon(p))
          .toList();
      expect(icons, hasLength(1));
      final iconCenter = tester.getCenter(find.byWidget(icons.first));

      final titleRect = tester.getRect(find.text(navPageLabel(p)));
      final hintRect = tester.getRect(hintFinder);
      final mid = (titleRect.top + hintRect.bottom) / 2;
      expect(
        (iconCenter.dy - mid).abs(),
        lessThan(8),
        reason:
            '图标中心 ${iconCenter.dy} 与文字块中线 $mid 差了 '
            '${(iconCenter.dy - mid).abs().toStringAsFixed(1)}',
      );
    }
  });

  testWidgets('设置首页那次备份用短日期，跟二级页一种写法', (tester) async {
    final now = DateTime.now();
    final todayNoon = DateTime(now.year, now.month, now.day, 12, 5);
    db.setSetting(BackupService.settingKey, todayNoon.toIso8601String());
    addTearDown(() => db.setSetting(BackupService.settingKey, ''));

    await pump(tester, const SettingsPage());

    final subtitle = tester
        .widgetList<Text>(find.byType(Text))
        .firstWhere((t) => (t.data ?? '').startsWith('上次备份'));
    final text = subtitle.data!;
    expect(
      text.contains('${now.year}-'),
      isFalse,
      reason: '「$text」还带着年份；今年的备份只写月日，跟二级页一致',
    );
    expect(text, contains('12:05'));
  });
}
