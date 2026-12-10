import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/bottom_bar.dart';

/// 底栏是一枚浮起的胶囊。
///
/// 历史：1.8.7 只解决了颜色（纸面同色 + 发丝顶线），形状还是"贴底一条带"；
/// 1.9.85 让它浮起来（四周各 8、圆角 24）；1.9.120 收窄压矮成真胶囊
/// （左右 28、底 12、圆角 36）；**1.9.122 把内容高从 72 压到 64**
/// （M3E flexible 档 + 关掉内层重复的安全区，见 `app.dart` 的 M3ENavigationBar）。
///
/// ⚠️ 规格变更说明（两处，都不是"改断言迁就实现"）：
/// 1. 1.9.120 把 8/80/24/88/104 换成了 28/12/72/36/84/100 —— 用户批复批四（U18）
///    明确要求底栏"短一点窄一点、做成悬浮胶囊型"，旧规格被覆盖；
/// 2. 1.9.122 把内容高 72 → 64，navBarInset 84 → 76，listBottom 100 → 92 ——
///    用户批复"导航栏胶囊内文字上下留空太大，出方案变窄"里的方案 B。
///    72 这一档本身是估算（135% 字号实测 110dp），新值来自实测量测。
/// 断言仍然逐条对应"规格说了什么"，只是规格换了值。
void main() {
  Widget host(Widget child, {Brightness brightness = Brightness.dark}) {
    return MaterialApp(
      theme: buildTheme(brightness),
      home: Scaffold(bottomNavigationBar: child),
    );
  }

  group('几何：四周留白', () {
    testWidgets('手机 392：左右各 28、底 12，胶囊不贴屏幕边', (tester) async {
      tester.view.physicalSize = const Size(392, 850);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        host(const AppFloatingBottomBar(child: SizedBox(height: 64))),
      );
      await tester.pump();

      final rect = tester.getRect(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      expect(rect.left, closeTo(AppSpace.barInsetX, 0.01));
      expect(rect.right, closeTo(392 - AppSpace.barInsetX, 0.01));
      expect(rect.bottom, closeTo(850 - AppSpace.barInsetBottom, 0.01));
      expect(rect.width, closeTo(392 - AppSpace.barInsetX * 2, 0.01));
      // 收窄的证据：355 < 392 - 8*2（1.9.85 的宽度 376）。窄了至少 20。
      expect(rect.width, lessThan(392 - 16 - 20));
    });

    testWidgets('有手势条时再往上让出安全区', (tester) async {
      tester.view.physicalSize = const Size(392, 850);
      tester.view.devicePixelRatio = 1.0;
      // viewPadding 才是"永远存在的系统占位"（手势条），padding 会被键盘顶掉。
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        host(const AppFloatingBottomBar(child: SizedBox(height: 64))),
      );
      await tester.pump();

      final rect = tester.getRect(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      // 850 - 34（手势条） - 12（底留白）
      expect(rect.bottom, closeTo(850 - 34 - AppSpace.barInsetBottom, 0.01));
    });
  });

  group('形状与底色', () {
    testWidgets('圆角 36、底色 surfaceContainerHigh、一根 outlineVariant', (tester) async {
      await tester.pumpWidget(
        host(const AppFloatingBottomBar(child: SizedBox(height: 64))),
      );
      await tester.pump();

      final box = tester.widget<Container>(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      final deco = box.decoration! as BoxDecoration;
      final scheme = buildTheme(Brightness.dark).colorScheme;

      expect(deco.color, scheme.surfaceContainerHigh);
      expect(
        deco.color,
        isNot(scheme.surface),
        reason: '和纸面同色就浮不起来，必须高一档',
      );
      expect(
        (deco.borderRadius! as BorderRadius).topLeft.x,
        closeTo(AppRadius.bar, 0.01),
      );
      expect(AppRadius.bar, 36);
      // 胶囊的判据：圆角 × 2 不小于高度，两端各是一个半圆。
      expect(
        AppRadius.bar * 2,
        greaterThanOrEqualTo(AppSpace.navBarHeight),
        reason: '圆角不够高的一半，读出来只是圆角矩形，不是胶囊',
      );
      final border = deco.border! as Border;
      expect(border.top.width, 1);
      expect(border.top.style, BorderStyle.solid);
      expect(
        border.top.color.withValues(alpha: 1),
        scheme.outlineVariant,
        reason: '描边色仍是 outlineVariant，只是压到 .9',
      );
      // 1.9.120：加了全站唯一那条阴影。1.9.85 的"不加阴影"前提是胶囊几乎通栏、
      // 投影没有落下去的地方；收窄到 355 之后两侧各 28 的纸面带得住这点投影。
      expect(deco.boxShadow, AppShadows.card);
      expect(deco.boxShadow, hasLength(1), reason: '全站只有这一条阴影');
      expect(box.clipBehavior, Clip.antiAlias);
    });

    testWidgets('浅色主题同一套参数，不改回纸面色', (tester) async {
      await tester.pumpWidget(
        host(
          const AppFloatingBottomBar(child: SizedBox(height: 64)),
          brightness: Brightness.light,
        ),
      );
      await tester.pump();

      final box = tester.widget<Container>(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      final deco = box.decoration! as BoxDecoration;
      final scheme = buildTheme(Brightness.light).colorScheme;
      expect(deco.color, scheme.surfaceContainerHigh);
      expect(deco.color, isNot(scheme.surface));
    });
  });

  group('联动：留白必须跟着底栏一起动', () {
    test('navBarInset = 内容 64 + 底留白 12', () {
      expect(AppSpace.barInsetX, 28);
      expect(AppSpace.barInsetBottom, 12);
      expect(AppSpace.navBarHeight, 64);
      expect(
        AppSpace.navBarInset,
        AppSpace.navBarHeight + AppSpace.barInsetBottom,
      );
      expect(AppSpace.navBarInset, closeTo(76, 0.001));
    });

    test('列表底部留白 = 占位 + 16 的呼吸，最后一条不会从胶囊下透出', () {
      expect(
        AppSpace.listBottom,
        closeTo(AppSpace.navBarInset + AppSpace.lg, 0.001),
      );
      expect(AppSpace.listBottom, closeTo(92, 0.001));
      expect(
        AppSpace.listBottom,
        greaterThan(AppSpace.navBarInset + AppSpace.sm - 0.001),
      );
    });
  });
}
