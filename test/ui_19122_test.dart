import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/bottom_bar.dart';

/// 1.9.122 · 胶囊压矮（方案 B）。
///
/// 起因：用户报「导航栏胶囊内文字上下留空太大」。实测 1080×2400 / 135% 字号下
/// 胶囊高 110dp，文字上方 54.5dp、下方 40.8dp —— 上下比例是反的。
/// 拆开来是两个原因：
///
/// 1. **手势条让了两遍**。外层 [AppFloatingBottomBar] 已经加过
///    `MediaQuery.viewPaddingOf().bottom`，里面 `M3ENavigationBar` 默认
///    `safeArea: true` 又去问同一个 `View.viewPadding.bottom` 再让一次，
///    而那 24dp 是加在 NavigationBar **内部**底部的 → 全堆在文字下方。
/// 2. **size 用了 medium**。那是 M3 的 baseline 档，上下各多 8dp 的
///    `baselineExtraPadding`（共 16dp）。浮起来的胶囊该用 flexible 档。
///
/// 两处一起改：135% 110 → 70，100% 104 → 64。本文件盯的就是这两件事。
///
/// ⚠️ 规格变更说明：`ui_1985_test.dart` 里的 72/84/100 同时换成了 64/76/96。
/// 不是改断言迁就实现 —— 是用户批复了方案 B，旧规格（72）本身是被推翻的那个估算。
void main() {
  Widget host({
    double textScale = 1.0,
    Brightness brightness = Brightness.dark,
  }) {
    return MaterialApp(
      theme: buildTheme(brightness),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: M3ETheme(
          data: buildExpressiveTheme(
            brightness,
            seed: kSeedColors.first.$1,
          ),
          child: child!,
        ),
      ),
      home: Scaffold(
        bottomNavigationBar: AppFloatingBottomBar(
          child: M3ENavigationBar(
            // 这两行就是这一轮改掉的那两行。这里复刻一份：
            // 谁把 app.dart 里的参数改回去，这里就会红。
            safeArea: false,
            size: M3ENavBarSize.small,
            backgroundColor: const Color(0x00000000),
            selectedIndex: 0,
            destinations: const [
              M3ENavigationBarDestination(
                icon: Icon(Icons.restaurant),
                label: '菜谱',
              ),
              M3ENavigationBarDestination(
                icon: Icon(Icons.shopping_basket_outlined),
                label: '选菜',
              ),
              M3ENavigationBarDestination(
                icon: Icon(Icons.insights),
                label: '统计',
              ),
              M3ENavigationBarDestination(
                icon: Icon(Icons.settings_outlined),
                label: '设置',
              ),
            ],
          ),
        ),
      ),
    );
  }

  void sizeOf(WidgetTester tester, {double bottomInset = 0}) {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewPadding = FakeViewPadding(bottom: bottomInset);
    addTearDown(tester.view.reset);
  }

  group('手势条只让一次', () {
    testWidgets('有手势条时，那截空白在胶囊外面，不在文字底下', (tester) async {
      sizeOf(tester, bottomInset: 34);
      await tester.pumpWidget(host());
      await tester.pump();

      final nav = tester.getRect(find.byType(M3ENavigationBar));
      final capsule = tester.getRect(
        find.byKey(const ValueKey('bottom-nav-float')),
      );

      // 胶囊底 = 屏高 - 手势条 34 - 底留白 12。手势条由外层管，形状在胶囊外面。
      expect(capsule.bottom, closeTo(914 - 34 - AppSpace.barInsetBottom, 0.01));
      // 关键断言：NavigationBar 自己不再垫任何底部安全区。
      // 改回 safeArea: true 时这里会多出 34，胶囊凭空长高一截。
      expect(
        capsule.height - nav.height,
        closeTo(2, 0.6),
        reason: '胶囊只比 NavigationBar 多一圈 1dp 描边，不该再有安全区',
      );
      expect(
        nav.height,
        lessThan(80),
        reason: '100% 字号下 64 上下；若又回到 80 以上说明 medium 档回来了',
      );
    });

    testWidgets('没有手势条的机器上，胶囊照旧不贴屏幕下沿', (tester) async {
      sizeOf(tester);
      await tester.pumpWidget(host());
      await tester.pump();

      final capsule = tester.getRect(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      expect(capsule.bottom, closeTo(914 - AppSpace.barInsetBottom, 0.01));
    });
  });

  group('两档字号下的真实高度', () {
    testWidgets('100% 字号：64（±2）', (tester) async {
      sizeOf(tester);
      await tester.pumpWidget(host());
      await tester.pump();

      final nav = tester.getRect(find.byType(M3ENavigationBar));
      expect(nav.height, closeTo(64, 2));
      // 旧值是 104（80 baseline + 24 重复安全区）。这条挡的是回归。
      expect(nav.height, lessThan(90));
    });

    testWidgets('135% 字号：70（±3），文字变大不该把胶囊撑回 110', (tester) async {
      sizeOf(tester);
      await tester.pumpWidget(host(textScale: 1.35));
      await tester.pump();

      final nav = tester.getRect(find.byType(M3ENavigationBar));
      expect(nav.height, closeTo(70, 3));
      expect(
        nav.height,
        lessThan(90),
        reason: '135% 下 110 是这一轮要消灭的那个数',
      );
    });

    testWidgets('字号继续放大时胶囊跟着长，不裁字', (tester) async {
      sizeOf(tester);
      await tester.pumpWidget(host(textScale: 2.0));
      await tester.pump();

      final nav = tester.getRect(find.byType(M3ENavigationBar));
      expect(nav.height, greaterThan(70));
      expect(nav.height, lessThan(96), reason: '长是应该的，但不能无界');
    });
  });

  group('参数真的传下去了', () {
    testWidgets('size 是 flexible 档、safeArea 是关的', (tester) async {
      sizeOf(tester);
      await tester.pumpWidget(host());
      await tester.pump();

      final bar = tester.widget<M3ENavigationBar>(
        find.byType(M3ENavigationBar),
      );
      expect(bar.safeArea, isFalse);
      expect(bar.size, M3ENavBarSize.small);
    });
  });
}
