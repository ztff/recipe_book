import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/app.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_floating_action_bar.dart';

/// 1.9.125 悬浮第四批：两处"浮"和两处"钉"。
///
/// 锁的是四件容易悄悄失效的事：
/// 1. 设置模型里两个新开关的默认值与联动；
/// 2. 操作条浮起来是**胶囊**（999）而不是圆角矩形，且带影带描边；
/// 3. 首页搜索条真的成了 pinned header（不是"看起来钉住"）；
/// 4. 设置页三个分组标题都成了 pinned header —— 这一条只有换掉 ListView
///    才可能成立，所以它同时是"结构改对了"的证据。
void main() {
  group('AppSettings 的两处悬浮开关', () {
    test('默认都开', () {
      const s = AppSettings();
      expect(s.floatActionBar, isTrue, reason: '这一版要的就是"该按的常在手上"');
      expect(s.stickyHeaders, isTrue, reason: '搜索条和分组标题默认钉住');
    });

    test('各自能单独关掉，互不影响', () {
      const base = AppSettings();
      expect(base.copyWith(floatActionBar: false).stickyHeaders, isTrue);
      expect(base.copyWith(stickyHeaders: false).floatActionBar, isTrue);
      expect(base.copyWith(floatActionBar: false).floatActionBar, isFalse);
      expect(base.copyWith(stickyHeaders: false).stickyHeaders, isFalse);
    });
  });

  group('AppFloatingActionBar', () {
    Future<void> pump(WidgetTester tester, {required bool floating}) async {
      tester.view.physicalSize = const Size(392, 850);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            bottomNavigationBar: AppFloatingActionBar(
              floating: floating,
              child: const SizedBox(height: 52, width: double.infinity),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('悬浮：左右留白、胶囊圆角、投影、描边', (tester) async {
      await pump(tester, floating: true);
      final finder = find.byKey(const ValueKey('floating-action-bar'));
      expect(finder, findsOneWidget);

      final rect = tester.getRect(finder);
      expect(rect.left, closeTo(AppSpace.page, 0.01));
      expect(rect.right, closeTo(392 - AppSpace.page, 0.01));

      final deco =
          tester.widget<Container>(finder).decoration! as BoxDecoration;
      // 999 而不是半高：内容高度跟着字号长（详情页 52、烹饪模式更高），
      // 写死半高会在 135% 字号下变成圆角矩形。
      expect(deco.borderRadius, BorderRadius.circular(AppRadius.pill));
      expect(deco.boxShadow, AppShadows.card);
      expect(deco.border, isA<Border>());
    });

    testWidgets('不悬浮：没有胶囊那一层，按钮直接落在纸上', (tester) async {
      await pump(tester, floating: false);
      expect(find.byKey(const ValueKey('floating-action-bar')), findsNothing);
      // 内容还在，只是没有外壳。
      expect(find.byType(SizedBox), findsWidgets);
    });

    testWidgets('让位高度按形态算：悬浮 68、贴底 52，各自再加呼吸与手势条', (tester) async {
      tester.view.physicalSize = const Size(392, 850);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewPadding = const FakeViewPadding(bottom: 24);
      addTearDown(tester.view.reset);

      late double floatingH;
      late double plainH;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Builder(
            builder: (context) {
              floatingH = AppFloatingActionBar.clearanceOf(context);
              plainH = AppFloatingActionBar.clearanceOf(
                context,
                floating: false,
              );
              return const SizedBox();
            },
          ),
        ),
      );
      // ⚠️ 规格变更（1.9.126 D-U20d）：贴底形态以前返回 `手势 + 8`，
      // 少了按钮自己那 52——非悬浮页面的底栏同样是 52 高的实心条，
      // 只让 8 等于内容压在按钮上。现在两种形态同口径：
      // 悬浮 = 8 + 68 + 12 + 手势 24 = 112；贴底 = 8 + 52 + 12 + 手势 24 = 96。
      expect(floatingH, closeTo(8 + 68 + 12 + 24, 0.01));
      expect(plainH, closeTo(8 + 52 + 12 + 24, 0.01));
    });
  });

  group('吸顶（pinned header）', () {
    late AppDb db;

    setUpAll(() {
      db = AppDb.memory();
      app.appDb = db;
    });

    setUp(() => db.wipeAll());

    Future<void> pumpShell(WidgetTester tester) async {
      tester.view.physicalSize = const Size(392, 872);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewPadding = const FakeViewPadding(bottom: 24);
      tester.view.padding = const FakeViewPadding(bottom: 24);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const HomeShell(),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    /// 某个页面里所有 `SliverPersistentHeader` 的 pinned 值。
    List<bool> pinnedOf<T extends Widget>(WidgetTester tester) {
      final view = tester.widget<CustomScrollView>(
        find
            .descendant(
              of: find.byType(T),
              matching: find.byType(CustomScrollView),
            )
            .first,
      );
      return [
        for (final s in view.slivers)
          if (s is SliverPersistentHeader) s.pinned,
      ];
    }

    testWidgets('首页搜索条是一条 pinned header', (tester) async {
      await pumpShell(tester);
      final pinned = pinnedOf<RecipeListPage>(tester);
      expect(pinned.length, 1, reason: '副标题跟着滚，只有搜索 + 筛选这一块钉');
      expect(pinned.single, isTrue);
    });

    testWidgets('设置页三个分组标题都在钉', (tester) async {
      await pumpShell(tester);
      await tester.tap(find.text('设置').last);
      await tester.pumpAndSettle();

      final pinned = pinnedOf<SettingsPage>(tester);
      expect(pinned.length, 3, reason: '界面 / 数据 / 其他，各一条');
      expect(pinned.every((p) => p), isTrue);
    });
  });
}
