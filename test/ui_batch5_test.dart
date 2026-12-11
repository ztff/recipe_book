// 批五 b/c · U19b 动态取色 + U19c 液体玻璃（1.9.124）。
//
// 测绘在 `docs/ui-review-1.9.md` §76，批复「1」= b1（系统 primary 直接当种子）
// + c1（内沿高光）+ 洋红色相偏移。这篇守四件事：
//
//   1. 动态取色默认关，关着时种子永远是手选那一支；
//   2. 系统给不出色（Android 12 以下 / 桌面端）时退回手选色，不是空种子；
//   3. 洋红那一段色相被拉走，其它色相一点不动；
//   4. 玻璃那层光只在开磨砂时出现——关掉磨砂还留着就是一道莫名其妙的亮边。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/appearance_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/bottom_bar.dart';
import 'package:recipe_book/widgets/glass.dart';

void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui_batch5_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings();
  });

  group('U19b 动态取色', () {
    test('默认关；关着时系统色给什么都不用', () {
      const s = AppSettings();
      expect(s.dynamicColor, isFalse);
      expect(s.seedFor(const Color(0xFF6750A4)), s.seedColor);
      expect(s.seedFor(null), s.seedColor);
    });

    test('开着且系统给得出，种子换成系统色', () {
      const s = AppSettings(dynamicColor: true);
      const system = Color(0xFF6750A4);
      expect(s.seedFor(system), system);
    });

    test('开着但设备给不出，退回手选色', () {
      const s = AppSettings(dynamicColor: true);
      expect(
        s.seedFor(null),
        s.seedColor,
        reason: 'Android 12 以下 / 桌面端拿不到系统色，不能把主题变成"没有种子"',
      );
    });

    test('存得住：写完读回来还是开着', () {
      const AppSettings(dynamicColor: true).persist(db);
      expect(AppSettings.load(db).dynamicColor, isTrue);
      // 反面：默认值不能被写成 1，否则老库升上来会自己变成跟随壁纸。
      const AppSettings().persist(db);
      expect(AppSettings.load(db).dynamicColor, isFalse);
    });
  });

  group('洋红色相偏移', () {
    test('300–330° 的种子被往红侧拉 20°', () {
      // #8E4585 是系统粉那一支的初值（迈阿密紫带洋红），色相约 306°。
      const seed = Color(0xFF8E4585);
      final before = HSLColor.fromColor(seed).hue;
      final after = HSLColor.fromColor(appAccentColor(Brightness.light, seed))
          .hue;
      expect(before, inInclusiveRange(300, 330), reason: '样本没落在洋红带里，测不到东西');
      expect(after, lessThan(300), reason: '落地后仍是 #B73AA8 那种"粉得发亮"，说明偏移没生效');
      expect(after, inInclusiveRange(275, 295), reason: '目标 306 - 20 = 286');
    });

    test('其它色相一点不动', () {
      // 海盐蓝 205°、葱油橙 25°、紫苏紫 270°——270 刚好卡在洋红带外面。
      for (final seed in const [
        Color(0xFF2C6E9B),
        Color(0xFFD2601A),
        Color(0xFF7B5EA7),
      ]) {
        final before = HSLColor.fromColor(seed).hue;
        final after = HSLColor.fromColor(appAccentColor(Brightness.dark, seed))
            .hue;
        expect(after, closeTo(before, 1.0), reason: '手选六色的观感不能被这条改动碰到');
      }
    });
  });

  testWidgets('玻璃那层光只在开磨砂时出现', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    Future<void> pumpBar({required bool frosted, bool liquid = true}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: const SizedBox.shrink(),
            bottomNavigationBar: AppFloatingBottomBar(
              frosted: frosted,
              liquid: liquid,
              child: const SizedBox(height: 72, width: double.infinity),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // ⚠️ 规格变更（1.9.125 · U19c · 液态玻璃独立开关）
    //
    // 1.9.124 的口径是"光跟着磨砂走"：磨砂关 = 一律不画光。1.9.125 把光拆成
    // 独立开关后，"有没有光"只由 liquid 决定，磨砂关着也能只开光——这是需求，
    // 不是回退。原断言（frosted:false → findsNothing）守的是"别在实底上莫名其妙
    // 加亮边"，那条守的意图仍然成立：**光关掉时**实底上不许有光。
    await pumpBar(frosted: false, liquid: false);
    expect(find.byType(AppGlassSheen), findsNothing, reason: '光关掉时实底面色上不许有亮边');

    await pumpBar(frosted: true);
    expect(find.byType(AppGlassSheen), findsOneWidget);
    // 光必须让出点击：BoxDecoration 的 hitTest 按形状判点，DecoratedBox 会真的
    // 吃掉手势——1.9.124 首版没包 IgnorePointer，底栏四个 tab 全点不动。
    expect(
      find.ancestor(
        of: find.byType(AppGlassSheen),
        matching: find.byType(IgnorePointer),
      ),
      findsWidgets,
      reason: '玻璃高光层必须包 IgnorePointer，否则底栏点不动',
    );

    // 1.9.125 新增：光独立于磨砂。磨砂关、光开 → 仍然画（实底上只剩一圈
    // 内沿亮边 + 顶部白光），外观页副标题已经据实写了这件事。
    await pumpBar(frosted: false, liquid: true);
    expect(
      find.byType(AppGlassSheen),
      findsOneWidget,
      reason: '液态玻璃是独立开关，磨砂关着也要能单独开光',
    );
  });

  testWidgets('外观页有「跟随壁纸取色」这一行', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const AppearanceSettingsPage(),
      ),
    );
    // 不等 settle：这一页 initState 里会异步问一次系统色（测试环境没有那条
    // 通道，拿回 null），settle 前后都能读到这一行。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('主题色'), findsOneWidget);
    expect(find.text('跟随壁纸取色'), findsOneWidget);
  });
}
