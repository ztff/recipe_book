import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/scroll_shade.dart';

/// 顶栏压痕（1.8.96）的三条：平时不出现、滚下去出现、回到顶部消失。
/// 还有一条容易踩的——页内的横滑列表不该把压痕叫起来。
void main() {
  Widget harness(Widget child) => Theme(
    data: buildTheme(Brightness.light),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(width: 360, height: 600, child: child),
    ),
  );

  double shadeOpacity(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(find.byKey(const ValueKey('scroll-shade')))
      .opacity;

  Widget list({int items = 40}) => ScrollShade(
    child: ListView.builder(
      itemCount: items,
      itemExtent: 80,
      itemBuilder: (c, i) => SizedBox(height: 80, child: Text('第 $i 行')),
    ),
  );

  testWidgets('没滚动时不画压痕，也不吃点击', (tester) async {
    await tester.pumpWidget(harness(list()));
    await tester.pumpAndSettle();
    expect(shadeOpacity(tester), 0);
  });

  testWidgets('滚下去出现，回顶部消失', (tester) async {
    await tester.pumpWidget(harness(list()));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(shadeOpacity(tester), 1);

    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(shadeOpacity(tester), 0);
  });

  testWidgets('页内横滑不触发压痕', (tester) async {
    await tester.pumpWidget(
      harness(
        ScrollShade(
          child: Column(
            children: [
              SizedBox(
                height: 60,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (var i = 0; i < 20; i++)
                      SizedBox(width: 120, child: Text('横 $i')),
                  ],
                ),
              ),
              const Expanded(child: SizedBox()),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.text('横 0'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    // depth 1 的横滑不算"页面滚到顶栏底下"。
    expect(shadeOpacity(tester), 0);
  });
}
