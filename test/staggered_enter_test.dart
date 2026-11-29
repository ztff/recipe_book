import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/motion.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/staggered_enter.dart';

Widget _wrap(Widget child, {bool disableAnimations = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: disableAnimations),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: child),
  ),
);

/// 取当前动画透明度；没有 Opacity 组件（不走动画）时按完全不透明算。
double _opacity(WidgetTester tester) {
  final list = tester.widgetList<Opacity>(find.byType(Opacity));
  if (list.isEmpty) return 1;
  return list.first.opacity;
}

void main() {
  testWidgets('进场：从 0 淡到 1，走到 1 就停', (tester) async {
    await tester.pumpWidget(_wrap(const StaggeredEnter(child: Text('x'))));
    expect(_opacity(tester), 0);

    await tester.pump(const Duration(milliseconds: 110));
    expect(_opacity(tester), greaterThan(0));
    expect(_opacity(tester), lessThan(1));

    await tester.pump(const Duration(milliseconds: 400));
    expect(_opacity(tester), 1);
  });

  testWidgets('错峰：index 越大起始越晚', (tester) async {
    await tester.pumpWidget(
      _wrap(const StaggeredEnter(index: 2, child: Text('x'))),
    );
    // 2 × 40ms = 80ms 之后才起步，60ms 时还不该动
    await tester.pump(const Duration(milliseconds: 60));
    expect(_opacity(tester), 0);

    await tester.pump(const Duration(milliseconds: 400));
    expect(_opacity(tester), 1);
  });

  testWidgets('系统移除动画时直接可见，不建动画层', (tester) async {
    await tester.pumpWidget(
      _wrap(const StaggeredEnter(child: Text('x')), disableAnimations: true),
    );
    expect(find.byType(Opacity), findsNothing);
    expect(find.text('x'), findsOneWidget);
  });

  testWidgets('enabled=false 时不动', (tester) async {
    await tester.pumpWidget(
      _wrap(const StaggeredEnter(enabled: false, child: Text('x'))),
    );
    expect(find.byType(Opacity), findsNothing);
  });

  test('封面 Hero tag 带菜谱 id，同名菜不会互抢', () {
    expect(AppMotion.coverTag(1), isNot(AppMotion.coverTag(2)));
    expect(AppMotion.coverTag(7), contains('7'));
  });
}
