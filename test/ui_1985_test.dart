import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/bottom_bar.dart';

/// 1.9.85 A3：底栏浮起来。
///
/// 1.8.7 只解决了颜色（纸面同色 + 发丝顶线），形状还是"贴底一条带"：左右下
/// 三边全压在屏幕边缘，内容读到底就是一刀切。这一版改成四周各留 8、圆角 24、
/// 底色抬一档的胶囊。这里钉住三件事，避免以后"顺手"改回去：
///
/// 1. 几何——左右 8、下 8（外加系统手势条），底边不贴屏幕；
/// 2. 形状与底色——24 圆角 + `surfaceContainerHigh` + 一根 `outlineVariant`；
/// 3. 联动——`navBarInset` 比旧值大 8、`listBottom` 跟着让出这 8，
///    否则列表最后一条会从胶囊底下透出来。
void main() {
  Widget host(Widget child, {Brightness brightness = Brightness.dark}) {
    return MaterialApp(
      theme: buildTheme(brightness),
      home: Scaffold(bottomNavigationBar: child),
    );
  }

  group('几何：四周留白', () {
    testWidgets('手机 392：左右各 8、底 8，胶囊不贴屏幕边', (tester) async {
      tester.view.physicalSize = const Size(392, 850);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        host(const AppFloatingBottomBar(child: SizedBox(height: 80))),
      );
      await tester.pump();

      final rect = tester.getRect(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      expect(rect.left, closeTo(AppSpace.barFloat, 0.01));
      expect(rect.right, closeTo(392 - AppSpace.barFloat, 0.01));
      expect(rect.bottom, closeTo(850 - AppSpace.barFloat, 0.01));
      expect(rect.width, closeTo(392 - AppSpace.barFloat * 2, 0.01));
    });

    testWidgets('有手势条时再往上让出安全区', (tester) async {
      tester.view.physicalSize = const Size(392, 850);
      tester.view.devicePixelRatio = 1.0;
      // viewPadding 才是"永远存在的系统占位"（手势条），padding 会被键盘顶掉。
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        host(const AppFloatingBottomBar(child: SizedBox(height: 80))),
      );
      await tester.pump();

      final rect = tester.getRect(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      // 850 - 34（手势条） - 8（浮起留白）
      expect(rect.bottom, closeTo(850 - 34 - AppSpace.barFloat, 0.01));
    });
  });

  group('形状与底色', () {
    testWidgets('圆角 24、底色 surfaceContainerHigh、一根 outlineVariant', (tester) async {
      await tester.pumpWidget(
        host(const AppFloatingBottomBar(child: SizedBox(height: 80))),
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
      expect(AppRadius.bar, 24);
      final border = deco.border! as Border;
      expect(border.top.width, 1);
      expect(border.top.style, BorderStyle.solid);
      expect(
        border.top.color.withValues(alpha: 1),
        scheme.outlineVariant,
        reason: '描边色仍是 outlineVariant，只是压到 .9',
      );
      // 不做阴影、不做模糊：这一版浮起来只靠底色和留白
      expect(deco.boxShadow, isNull);
      expect(box.clipBehavior, Clip.antiAlias);
    });

    testWidgets('浅色主题同一套参数，不改回纸面色', (tester) async {
      await tester.pumpWidget(
        host(
          const AppFloatingBottomBar(child: SizedBox(height: 80)),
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
    test('navBarInset = 内容 80 + 浮起 8', () {
      expect(AppSpace.barFloat, 8);
      expect(AppSpace.navBarHeight, 80);
      expect(AppSpace.navBarInset, AppSpace.navBarHeight + AppSpace.barFloat);
      expect(AppSpace.navBarInset, closeTo(88, 0.001));
    });

    test('列表底部留白比旧值（96）多给 8，最后一条不会从胶囊下透出', () {
      expect(AppSpace.listBottom, closeTo(96 + AppSpace.barFloat, 0.001));
      expect(AppSpace.listBottom, closeTo(104, 0.001));
      // 底栏占 88，留 104 → 最后一条离胶囊还有 16 的呼吸
      expect(
        AppSpace.listBottom,
        greaterThan(AppSpace.navBarInset + AppSpace.sm - 0.001),
      );
    });
  });
}
