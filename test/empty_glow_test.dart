import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/empty_glow.dart';

/// 空态光池（1.8.93 起，1.8.97 收半径）的参数守卫。
///
/// 半径是**短边的倍数**：1.1 在 1080 宽上等于 1188px，比整块空态区域还大，
/// 渐变被摊平成"整页泛黄"（实测只差 8/255）。这条测试就是把 0.62 钉住，
/// 免得以后有人觉得"光太淡"又调回 1.0 以上。
void main() {
  RadialGradient gradientOf(WidgetTester tester) {
    final box = tester.widget<DecoratedBox>(
      find.descendant(
        of: find.byType(EmptyGlow),
        matching: find.byType(DecoratedBox),
      ).first,
    );
    return (box.decoration as BoxDecoration).gradient! as RadialGradient;
  }

  Widget harness(Widget child, Brightness b) => Theme(
    data: buildTheme(b),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(width: 360, height: 640, child: child),
    ),
  );

  testWidgets('半径 0.62、stops 到 0.82 才归零', (tester) async {
    await tester.pumpWidget(harness(const EmptyGlow(child: SizedBox()), Brightness.light));
    final g = gradientOf(tester);
    expect(g.radius, 0.62);
    expect(g.stops, const [0, 0.82]);
    expect(g.colors.last.a, 0);
  });

  testWidgets('浅色 12%、深色 16%', (tester) async {
    await tester.pumpWidget(harness(const EmptyGlow(child: SizedBox()), Brightness.light));
    expect(gradientOf(tester).colors.first.a, closeTo(0.12, 0.001));

    await tester.pumpWidget(harness(const EmptyGlow(child: SizedBox()), Brightness.dark));
    expect(gradientOf(tester).colors.first.a, closeTo(0.16, 0.001));
  });
}
