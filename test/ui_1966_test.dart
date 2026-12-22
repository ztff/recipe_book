import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/features/settings/about_settings_page.dart';
import 'package:recipe_book/features/settings/appearance_settings_page.dart';
import 'package:recipe_book/features/settings/cook_settings_page.dart';
import 'package:recipe_book/features/settings/cover_check_page.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/features/settings/ingredient_rules_page.dart';
import 'package:recipe_book/features/settings/missing_covers_page.dart';
import 'package:recipe_book/features/settings/nav_order_settings_page.dart';
import 'package:recipe_book/features/settings/recognition_settings_page.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_surfaces.dart';

/// 1.9.66：说明文字只有两种写法。
///
/// 1.9.65 只把两页的"卡片后说明"收进 `AppNote`，其余页面还各写一套：
/// 设置页页脚是 `label 11.5` 再乘 0.8 透明度、底部导航栏页页脚用 `outline`、
/// 顶部说明没有字号（继承 14）。135% 下那几行灰到几乎看不见，
/// 同一屏里三种"说明"看起来像三种东西。
///
/// 这一版定成两个角色：
/// - 页面顶部：`AppIntro`（15 / 行高 1.5 / onSurfaceVariant）
/// - 卡片下面：`AppNote`（13 / 行高 1.6 / onSurfaceVariant，1.9.65 已用）
void main() {
  setUpAll(() async {
    app.appDb = AppDb.memory();
    await ensureSeed(app.appDb);
    appImageDir = Directory.systemTemp.createTempSync('ui1966_');
  });
  setUp(() {
    appSettings.value = const AppSettings();
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    double textScale = 1.35,
    bool dark = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    tester.platformDispatcher.platformBrightnessTestValue =
        dark ? Brightness.dark : Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  TextStyle styleOf(WidgetTester tester, String text) {
    final t = tester.widget<Text>(find.text(text));
    return t.style ?? const TextStyle();
  }

  /// 1.9.138：设置页页脚挂在 CustomScrollView 最后一条 sliver，135% 字号下
  /// 首屏不在懒加载范围里，直接 find.text 找不到——先把它滚出来再断言。
  Future<void> reveal(WidgetTester tester, String text) async {
    final f = find.text(text);
    if (f.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        f,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }
  }

  group('两个角色', () {
    testWidgets('底部导航栏页：顶部用 AppIntro，页脚用 AppNote', (tester) async {
      await pumpPage(tester, const NavOrderSettingsPage());

      expect(find.byType(AppIntro), findsOneWidget);
      expect(find.byType(AppNote), findsOneWidget);

      final intro = styleOf(tester, '调整底部四个入口的先后。手机上从左到右，宽屏从上到下。');
      expect(intro.fontSize, AppType.body);
      expect(intro.height, 1.5);

      final note = styleOf(tester, '改完立刻生效：当前停在哪一页不会变，不会被顺序带着跳走。');
      expect(note.fontSize, AppType.caption);
      expect(note.height, 1.6);
    });

    testWidgets('设置页页脚：从 11.5 × 0.8 的淡灰升到 caption 实色', (tester) async {
      await pumpPage(tester, const SettingsPage());
      await reveal(tester, '所有数据只存在这台手机上，不上传。');

      final note = styleOf(tester, '所有数据只存在这台手机上，不上传。');
      expect(note.fontSize, AppType.caption, reason: '原来 11.5，135% 下太小');
      expect(note.color?.a, 1.0, reason: '原来乘了 0.8 透明度，太淡');
    });

    testWidgets('两种说明都用一个颜色，不再分成 outline / 80% 灰两档', (tester) async {
      await pumpPage(tester, const SettingsPage());
      await reveal(tester, '所有数据只存在这台手机上，不上传。');
      final pageNote = styleOf(tester, '所有数据只存在这台手机上，不上传。');

      await pumpPage(tester, const NavOrderSettingsPage());
      final intro = styleOf(tester, '调整底部四个入口的先后。手机上从左到右，宽屏从上到下。');
      final navNote = styleOf(tester, '改完立刻生效：当前停在哪一页不会变，不会被顺序带着跳走。');

      expect(pageNote.color, intro.color);
      expect(pageNote.color, navNote.color);
    });
  });

  group('设置里九个页面在 135% 下都排得开', () {
    final pages = <String, Widget Function()>{
      '设置': () => const SettingsPage(),
      '外观': () => const AppearanceSettingsPage(),
      '烹饪模式': () => const CookSettingsPage(),
      '底部导航栏': () => const NavOrderSettingsPage(),
      '数据与备份': () => const DataSettingsPage(),
      '识别': () => const RecognitionSettingsPage(),
      '识别规则': () => const IngredientRulesPage(),
      '封面体检': () => const CoverCheckPage(),
      '找不到封面': () => const MissingCoversPage(),
      '关于': () => const AboutSettingsPage(),
    };

    for (final entry in pages.entries) {
      testWidgets('${entry.key}：浅色与深色下都不溢出', (tester) async {
        for (final dark in <bool>[false, true]) {
          await pumpPage(tester, entry.value(), dark: dark);
          expect(
            tester.takeException(),
            isNull,
            reason: '${entry.key} 在${dark ? '深色' : '浅色'} 135% 下出现布局异常',
          );
        }
      });
    }
  });
}
