import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/app.dart';
import 'package:recipe_book/core/bottom_bar_extent.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/features/stats/stats_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/bottom_bar.dart';

/// 主壳开了 `extendBody`（1.9.121 · U19e）。
///
/// 为什么开：1.9.120 的磨砂底栏背后永远是空白纸面——`extendBody: false`
/// 把 body 挤出底栏高度，列表根本滚不到胶囊后面，那层玻璃只能对着纸糊。
/// 实测只看到"底色变透"（#231E18 → #191511），不是内容在玻璃下流动。
///
/// 开了之后有三条必须同时成立，少一条就是 bug：
/// 1. 可滚动页面的底部留白按底栏**实测**高度让位（`listBottomClearanceOf`）；
/// 2. 选菜页那条 68 高的操作条要抬到胶囊上方，否则会落进胶囊底下；
/// 3. 底栏高度不能写死——M3E 的 NavigationBar 按内容算高度，135% 字号下
///    从 72 长到 90 以上。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });

  setUp(() => db.wipeAll());

  // dpr 用 1：手势条高度直接按逻辑像素读，测试里的数不用再除一遍。
  const dpr = 1.0;
  const screenH = 872.0;
  const gestureBar = 24.0;

  Future<void> pumpShell(
    WidgetTester tester, {
    double bottomPadding = gestureBar,
  }) async {
    tester.view.physicalSize = const Size(392, 872);
    tester.view.devicePixelRatio = dpr;
    // 底栏底边留白读的是 viewPadding；只设 padding 不动它，测出来一律差一截。
    tester.view.viewPadding = FakeViewPadding(bottom: bottomPadding);
    tester.view.padding = FakeViewPadding(bottom: bottomPadding);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.dark), home: const HomeShell()),
    );
    // 底栏高度是 post-frame 量出来的，要多 pump 一帧让 setState 落地。
    await tester.pump();
    await tester.pump();
  }

  /// 主壳报出来的底栏实际高度。
  double extentOf(WidgetTester tester) =>
      tester.widget<BottomBarExtent>(find.byType(BottomBarExtent)).height;

  group('主壳', () {
    testWidgets('extendBody 打开，body 铺到胶囊底下', (tester) async {
      await pumpShell(tester);

      final shell = tester
          .widgetList<Scaffold>(find.byType(Scaffold))
          .firstWhere((s) => s.bottomNavigationBar != null);
      expect(shell.extendBody, isTrue, reason: '关着 extendBody，磨砂背后只会是空白纸面');
    });

    testWidgets('底栏高度是实测值，不是写死的 84', (tester) async {
      await pumpShell(tester);
      final bar = tester.getRect(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      // 报出来的高度 = 胶囊顶到屏幕底（含底部留白与手势条），所以比胶囊本身高。
      expect(extentOf(tester), greaterThan(bar.height));
      expect(extentOf(tester), closeTo(screenH - bar.top, 1.5));
    });

    testWidgets('宽屏走侧边 rail，没有浮起底栏也就不需要 extendBody', (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: const HomeShell(),
        ),
      );
      await tester.pump();

      expect(find.byType(AppFloatingBottomBar), findsNothing);
    });
  });

  group('留白口径', () {
    testWidgets('拿不到主壳测量值时退回估算：胶囊 + 手势条 + 呼吸', (tester) async {
      tester.view.physicalSize = const Size(392, 872);
      tester.view.devicePixelRatio = dpr;
      tester.view.viewPadding = const FakeViewPadding(bottom: gestureBar);
      addTearDown(tester.view.reset);

      double? clearance;
      double? listBottom;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            clearance = bottomBarClearanceOf(context);
            listBottom = listBottomClearanceOf(context);
            return const SizedBox.shrink();
          },
        ),
      );
      expect(clearance, AppSpace.navBarInset + gestureBar);
      expect(listBottom, AppSpace.navBarInset + gestureBar + AppSpace.lg);
    });

    testWidgets('有主壳测量值时按实测走', (tester) async {
      double? clearance;
      await tester.pumpWidget(
        BottomBarExtent(
          height: 132,
          child: Builder(
            builder: (context) {
              clearance = bottomBarClearanceOf(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(clearance, 132);
    });
  });

  group('底部留白', () {
    testWidgets('首页列表底部留出胶囊 + 手势条', (tester) async {
      // 首页是 Sliver 列表，留白挂在 SliverPadding 上；设置页走 ListView，
      // 两条路径分开，各测一条（改一处漏一处是这类改动最常见的洞）。
      db.saveRecipe(
        RecipeDraft(
          name: '测试菜',
          servings: 2,
          ingredients: [DraftIngredient(name: '盐', qty: 1, unit: 'g')],
          steps: [DraftStep(text: '随便炒一下。')],
        ),
        'testdish',
      );
      await pumpShell(tester);

      final bottoms = tester
          .widgetList<SliverPadding>(find.byType(SliverPadding))
          .map((w) => w.padding.resolve(TextDirection.ltr).bottom);
      expect(bottoms, contains(extentOf(tester) + AppSpace.lg));
    });

    testWidgets('设置页列表底部留出胶囊 + 手势条', (tester) async {
      await pumpShell(tester);
      await tester.tap(find.text('设置').last);
      await tester.pumpAndSettle();

      // ⚠️ 结构变更（1.9.125）：设置页为了让分组标题能钉住，从
      // `ListView` 换成了 `CustomScrollView`（钉不住 Column 里的某个孩子）。
      // 这一条钉的规格没变——底部仍然留「底栏实测高 + 16」，只是这 16 现在
      // 挂在最后一条 `SliverPadding` 上，不再挂在 ListView 的 padding 上。
      final view = tester.widget<CustomScrollView>(
        find
            .descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(CustomScrollView),
            )
            .first,
      );
      final tail = view.slivers.last as SliverPadding;
      expect(
        tail.padding.resolve(TextDirection.ltr).bottom,
        extentOf(tester) + AppSpace.lg,
      );
    });

    testWidgets('统计页列表底部留出胶囊 + 手势条', (tester) async {
      await pumpShell(tester);
      await tester.tap(find.text('统计').last);
      await tester.pumpAndSettle();

      final list = tester.widget<ListView>(
        find
            .descendant(
              of: find.byType(StatsPage),
              matching: find.byType(ListView),
            )
            .first,
      );
      expect(
        list.padding!.resolve(TextDirection.ltr).bottom,
        extentOf(tester) + AppSpace.lg,
      );
    });

    testWidgets('选菜页操作条抬到胶囊上方，不落进胶囊底下', (tester) async {
      await pumpShell(tester);
      await tester.tap(find.text('选菜').first);
      await tester.pumpAndSettle();

      final scaffold = find
          .descendant(
            of: find.byType(PickTabPage),
            matching: find.byType(Scaffold),
          )
          .first;
      // 这一页自己的 Scaffold 底边应当落在胶囊上沿**再往上 `AppSpace.sm`**。
      // 1.9.122：胶囊压到 70 之后，clearance 的数值正好等于胶囊顶边，
      // 操作条会贴着胶囊（实测 3.4dp）。呼吸改成显式给的，不再靠测量误差。
      expect(
        tester.getRect(scaffold).bottom,
        closeTo(screenH - extentOf(tester) - AppSpace.sm, 1.0),
      );
      // 操作条仍在屏幕内（没被抬出可视区）。
      final bar = tester.getRect(
        find
            .descendant(
              of: find.byType(PickTabPage),
              matching: find.byType(SafeArea),
            )
            .last,
      );
      expect(bar.bottom, lessThanOrEqualTo(screenH - AppSpace.navBarInset));
      // 1.9.122：操作条与胶囊之间必须留出呼吸，不能贴死。
      final capsule = tester.getRect(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      expect(
        capsule.top - tester.getRect(scaffold).bottom,
        closeTo(AppSpace.sm, 1.0),
        reason: '贴着胶囊读成"两条连一起"，呼吸得写死给，不能靠测量误差',
      );
    });
  });
}
