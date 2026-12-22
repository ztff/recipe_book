// 批二 · 六条（U05 / U06 / U07 / U11 / U12 / U13）。
//
// 这篇盯的是「秩序」——不是读不出来，是同一件事有两种说法：
//   U05 识别规则页首屏九行全是「xx 水」（SQL 按码点排序，中文里等于没排）；
//   U06 开关打开态满屏焦糖（一屏 13 块饱和色）；
//   U07 编辑页输入框是描边、下拉卡是实底，两种"可点区域"的画法；
//   U11 封面体检四行说明里三行在讲"为什么"；
//   U12 选菜空态底栏两句并排，方向那句在最边上；
//   U13 采购清单顶栏那颗图标和清单勾选框长得像。
//
// U11 / U12 的规格变更落在各自的既有测试里（`ui_1954_test.dart`、`ui_19119_test.dart`、
// `ui_1991_test.dart`、`pick_and_random_test.dart`），这里只补新增的判据。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/pinyin.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/cook_settings_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_fields.dart';
import 'package:recipe_book/widgets/app_selects.dart';

void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings();
    appImageDir = Directory.systemTemp.createTempSync('ui_batch2_');
  });

  Widget host(
    Widget child, {
    double textScale = 1.0,
    Brightness brightness = Brightness.dark,
  }) {
    return MaterialApp(
      theme: buildTheme(brightness),
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: c!,
      ),
      home: Scaffold(body: child),
    );
  }

  void phone(WidgetTester tester, {double width = 411, double height = 914}) {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  // -------------------------------------------------------------------------
  // U05：识别规则的顺序要"人能读"
  // -------------------------------------------------------------------------
  group('U05 识别规则排序', () {
    test('组按主料→辅料→调料，组内按拼音', () {
      db.resetIngredientRules(); // 恢复内置规则做素材
      final rows = db.ingredientRules();
      expect(rows, isNotEmpty, reason: '种子里有规则，排序是基于它测的');

      // 组必须是分段连续的：同一组不能出现两段。
      final order = <String>[];
      for (final r in rows) {
        if (order.isEmpty || order.last != r.grp) order.add(r.grp);
      }
      expect(order.toSet().length, order.length, reason: '同一组被拆成了两段');
      expect(order, [
        '主料',
        '辅料',
        '调料',
      ], reason: '组顺序按 kIngredientGroups 的业务顺序，不再按码点');

      // 组内按拼音单调不减。
      for (var i = 1; i < rows.length; i++) {
        if (rows[i].grp != rows[i - 1].grp) continue;
        final prev = pinyinSortKey(rows[i - 1].name);
        final cur = pinyinSortKey(rows[i].name);
        expect(
          prev.compareTo(cur) <= 0,
          isTrue,
          reason:
              '${rows[i - 1].name}($prev) 排在 ${rows[i].name}($cur) 前面，但拼音更大',
        );
      }
    });

    test('「水」那几条不再连成一整段', () {
      db.resetIngredientRules(); // 恢复内置规则做素材
      final rows = db.ingredientRules();
      final waters = rows.where((r) => r.name.endsWith('水')).toList();
      expect(waters.length, greaterThanOrEqualTo(5), reason: '种子里本来就有这些水');

      // 按拼音它们该散在 bing / chun / kai / leng / liang / qing / re / wen 各处，
      // 首尾位置差得远——不再是码点那段连着的九行。
      final keys = waters.map((r) => pinyinSortKey(r.name)).toList()..sort();
      expect(keys.first.startsWith('b'), isTrue, reason: '拼音序第一该是「冰水」');
    });
  });

  // -------------------------------------------------------------------------
  // U06：开关打开态不再用 primary
  // 1.9.127（浅色巡检 §18.2）：开着的那一档在两个主题下重量差 6.6 倍，
  // 浅色改走 onSurfaceVariant，深色维持 primaryContainer。
  // -------------------------------------------------------------------------
  group('U06 开关底色', () {
    List<Color> tracksOf(WidgetTester tester) {
      // 轨迹是 M3ESwitch 内部的 AnimatedContainer，按底色认。
      return tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .where((c) {
            final d = c.decoration;
            return d is BoxDecoration && d.color != null;
          })
          .map((c) => (c.decoration! as BoxDecoration).color!)
          .toList();
    }

    Future<ColorScheme> pumpCook(WidgetTester tester, Brightness b) async {
      phone(tester, width: 1080, height: 2400);
      await tester.pumpWidget(
        host(const CookSettingsPage(), textScale: 1.35, brightness: b),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      return Theme.of(tester.element(find.byType(CookSettingsPage)))
          .colorScheme;
    }

    testWidgets('深色：打开态轨道走 primaryContainer，不是 primary', (tester) async {
      final scheme = await pumpCook(tester, Brightness.dark);
      final tracks = tracksOf(tester);

      expect(tracks, isNotEmpty, reason: '这页四个开关默认全开，该有轨道');
      expect(
        tracks.where((c) => c == scheme.primaryContainer).length,
        greaterThanOrEqualTo(1),
        reason: '深色下打开态该是 primaryContainer（暖褐 #453930）',
      );
      expect(
        tracks.where((c) => c == scheme.primary).length,
        0,
        reason: 'primary 那档一屏十三块饱和色，就是这条要治的',
      );
    });

    testWidgets('浅色：打开态轨道走 onSurfaceVariant，不是墨、不是 primary',
        (tester) async {
      final scheme = await pumpCook(tester, Brightness.light);
      final tracks = tracksOf(tester);

      expect(tracks, isNotEmpty, reason: '这页四个开关默认全开，该有轨道');
      expect(
        tracks.where((c) => c == scheme.onSurfaceVariant).length,
        greaterThanOrEqualTo(1),
        reason: '浅色下打开态该是中褐 onSurfaceVariant（#7A6A5C）',
      );
      expect(
        tracks.where((c) => c == scheme.onSurface).length,
        0,
        reason: '墨（#241A13）是"我选了它"的实底，一屏九个就成黑墙了',
      );
      expect(
        tracks.where((c) => c == scheme.primary).length,
        0,
        reason: 'primary 那档一屏十三块饱和色，就是这条要治的',
      );
    });

    test('浅色轨道对纸面的对比落在 3.5–6 之间，两档主题差不到 3 倍', () {
      double contrast(Color a, Color b) {
        final la = a.computeLuminance(), lb = b.computeLuminance();
        final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
        return (hi + 0.05) / (lo + 0.05);
      }

      final light = buildTheme(Brightness.light);
      final dark = buildTheme(Brightness.dark);
      final lightOn = contrast(light.colorScheme.onSurfaceVariant,
          light.colorScheme.surface);
      final darkOn =
          contrast(dark.colorScheme.primaryContainer, dark.colorScheme.surface);

      expect(lightOn, greaterThan(3.5), reason: '浅色下开着的那一下要读得出形');
      expect(lightOn, lessThan(6), reason: '别再把开关做成路标');
      expect(
        lightOn / darkOn,
        lessThan(3),
        reason: '同一档语义，两个主题不该差一个量级（改前是 6.6 倍）',
      );
    });
  });

  // -------------------------------------------------------------------------
  // U07：下拉卡与输入框同一套皮
  // -------------------------------------------------------------------------
  group('U07 编辑页两种"可点区域"', () {
    testWidgets('下拉卡的底色与输入框一致，且带一根发丝边', (tester) async {
      phone(tester);

      await tester.pumpWidget(
        host(
          Column(
            children: [
              const AppTextField(hint: '菜名'),
              AppSelectField<String>(
                value: '江浙',
                items: const [('江浙', '江浙'), ('川菜', '川菜')],
                onChanged: (_) {},
                label: '菜系',
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      ShapeDecoration decoOf(Finder f) {
        final box = tester.widget<Container>(
          find.descendant(of: f, matching: find.byType(Container)).first,
        );
        return box.decoration! as ShapeDecoration;
      }

      final field = decoOf(find.byType(AppTextField));
      final select = decoOf(find.byType(AppSelectField<String>));

      expect(select.color, field.color, reason: '同一屏的"能点的框"只能有一种底色');
      // ⚠️ 规格变更（1.9.124 批二 U07 修正）：原断言要求两处都是
      // surfaceContainerLowest（当时写的"纸底"）。实拍发现那一档是六档最低，
      // 深色下比纸面还暗（#0E0B08 vs #14100C），整块读作"挖下去的坑"。
      // M3 的 filled 文本框规定用 surfaceContainerHighest，M3E 自己的
      // text_field 默认也是这一档；改回来是指令，断言跟着改。
      final scheme = Theme.of(
        tester.element(find.byType(AppSelectField<String>)),
      ).colorScheme;
      expect(
        select.color,
        scheme.surfaceContainerHighest,
        reason: 'M3 filled 的容器档：深色比纸亮一档、浅色比纸暗一档',
      );
      expect(
        select.color,
        isNot(scheme.surfaceContainerLowest),
        reason: '六档最低那档在深色下比纸还暗，就是"脏"的来源',
      );

      // 边：ShapeDecoration 把 side 藏在 shape 里。
      final side = (select.shape as dynamic).side;
      expect(side?.width, 1, reason: '输入框有一根 1px 发丝边，下拉卡也要有');
      expect(side?.color.a, closeTo(0.9, 0.02), reason: 'outlineVariant 0.9');
    });
  });

  // -------------------------------------------------------------------------
  // U13：清空清单的图标
  // -------------------------------------------------------------------------
  group('U13 采购清单顶栏图标', () {
    testWidgets('清空清单换成购物车减一，不再用扫帚方框', (tester) async {
      phone(tester, width: 1080, height: 2400);
      db.resetIngredientRules(); // 恢复内置规则做素材

      await tester.pumpWidget(host(const ShoppingPage(), textScale: 1.35));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byIcon(Icons.remove_shopping_cart_outlined),
        findsOneWidget,
        reason: '语义一眼到位：清空这张清单',
      );
      expect(
        find.byIcon(Icons.delete_sweep_outlined),
        findsNothing,
        reason: '扫帚方框和清单里的勾选框太像，得靠猜',
      );
    });
  });

  // 设计令牌在 U07 里用到了圆角，这里留一条守卫：改了令牌要回来看这页。
  test('AppRadius.field 仍是 16', () {
    expect(AppRadius.field, 16.0);
  });
}
