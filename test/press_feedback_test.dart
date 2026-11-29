import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/motion.dart';
import 'package:recipe_book/widgets/press_scale.dart';

/// 按压与选中反馈的守护测试（1.9 P1）。
///
/// 这两层是全站手感的唯一来源，也最容易被后续改动悄悄吃掉：有人把
/// AnimatedScale 换成 SizedBox、或者把 enabled 判断写死成 true，界面上
/// 看不出来，只有手感变差。这里把它钉住。
///
/// 不 pump 整个 MaterialApp：被测的两个组件只依赖 MediaQuery 和
/// Directionality，少一层树，测试跑得也快。
void main() {
  double pressScaleOf(WidgetTester tester) =>
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;

  Widget host(Widget child, {bool disableAnimations = false}) {
    return MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: child),
      ),
    );
  }

  testWidgets('按下缩到按压值，松手回到 1', (WidgetTester tester) async {
    await tester.pumpWidget(
      host(const PressScale(child: SizedBox(width: 120, height: 48))),
    );
    expect(pressScaleOf(tester), 1);

    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(find.byType(PressScale)),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(pressScaleOf(tester), AppMotion.pressScale);

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 250));
    expect(pressScaleOf(tester), 1);
  });

  testWidgets('按下后开始滑动（滚列表）会立刻复位', (WidgetTester tester) async {
    await tester.pumpWidget(
      host(const PressScale(child: SizedBox(width: 120, height: 48))),
    );
    final Offset center = tester.getCenter(find.byType(PressScale));
    final TestGesture gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 150));
    expect(pressScaleOf(tester), AppMotion.pressScale);

    await gesture.moveBy(const Offset(0, -40));
    await tester.pump(const Duration(milliseconds: 250));
    expect(pressScaleOf(tester), 1);

    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('系统要求移除动画时完全不缩放', (WidgetTester tester) async {
    await tester.pumpWidget(
      host(
        const PressScale(child: SizedBox(width: 120, height: 48)),
        disableAnimations: true,
      ),
    );
    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(find.byType(PressScale)),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(pressScaleOf(tester), 1);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('enabled 为 false 的控件不响应按压', (WidgetTester tester) async {
    await tester.pumpWidget(
      host(
        const PressScale(
          enabled: false,
          child: SizedBox(width: 120, height: 48),
        ),
      ),
    );
    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(find.byType(PressScale)),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(pressScaleOf(tester), 1);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('选中时放大到峰值再回 1', (WidgetTester tester) async {
    Widget build(bool selected) => host(
      SelectionPop(
        selected: selected,
        child: const SizedBox(width: 80, height: 32),
      ),
    );

    double popScale() => tester
        .widget<ScaleTransition>(
          find.descendant(
            of: find.byType(SelectionPop),
            matching: find.byType(ScaleTransition),
          ),
        )
        .scale
        .value;

    await tester.pumpWidget(build(false));
    expect(popScale(), 1);

    await tester.pumpWidget(build(true));
    await tester.pump(const Duration(milliseconds: 80));
    expect(popScale(), greaterThan(1.0));

    await tester.pumpAndSettle();
    expect(popScale(), closeTo(1.0, 0.001));
  });
}
