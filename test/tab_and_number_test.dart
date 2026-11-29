import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/tab_visibility.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/animated_number.dart';
import 'package:recipe_book/widgets/tab_fade.dart';

Widget _wrap(Widget child, {bool disableAnimations = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: disableAnimations),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: child),
  ),
);

double _opacity(WidgetTester tester) {
  final list = tester.widgetList<Opacity>(find.byType(Opacity));
  if (list.isEmpty) return 1;
  return list.first.opacity;
}

void main() {
  group('AnimatedNumber', () {
    testWidgets('从 0 滚到目标值', (tester) async {
      await tester.pumpWidget(
        _wrap(const AnimatedNumber(value: 9, suffix: ' 次')),
      );
      expect(find.text('0 次'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 150));
      final mid = tester.widget<Text>(find.byType(Text)).data!;
      expect(mid, isNot('0 次'));
      expect(mid, isNot('9 次'));

      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('9 次'), findsOneWidget);
    });

    testWidgets('小数保留一位', (tester) async {
      await tester.pumpWidget(
        _wrap(const AnimatedNumber(value: 4, decimals: 1)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('4.0'), findsOneWidget);
    });

    testWidgets('没有数据时显示占位符，不建动画', (tester) async {
      await tester.pumpWidget(_wrap(const AnimatedNumber(value: null)));
      expect(find.text(AnimatedNumber.placeholder), findsOneWidget);
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    });

    testWidgets('移除动画时直接给终值', (tester) async {
      await tester.pumpWidget(
        _wrap(const AnimatedNumber(value: 12), disableAnimations: true),
      );
      expect(find.text('12'), findsOneWidget);
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    });

    testWidgets('切回来重新滚一遍', (tester) async {
      var visible = true;
      late StateSetter setInner;
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) {
              setInner = setState;
              return TabVisibility(
                visible: visible,
                child: const AnimatedNumber(value: 9, suffix: ' 次'),
              );
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('9 次'), findsOneWidget);

      // 切走：不重播，直接停在终值
      setInner(() => visible = false);
      await tester.pump();
      expect(find.text('9 次'), findsOneWidget);

      // 切回来：从 0 重新滚
      setInner(() => visible = true);
      await tester.pump();
      expect(find.text('0 次'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('9 次'), findsOneWidget);
    });
  });

  group('TabFade', () {
    testWidgets('换页时淡入，走完到不透明', (tester) async {
      var index = 0;
      late StateSetter setInner;
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) {
              setInner = setState;
              return TabFade(index: index, child: const Text('p'));
            },
          ),
        ),
      );
      // 首帧不该播进场：进来就是清楚的
      expect(_opacity(tester), 1);

      setInner(() => index = 1);
      await tester.pump();
      expect(_opacity(tester), lessThan(0.1));

      await tester.pump(const Duration(milliseconds: 400));
      expect(_opacity(tester), 1);
    });

    testWidgets('同一页重建不重播', (tester) async {
      var index = 0;
      late StateSetter setInner;
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) {
              setInner = setState;
              return TabFade(index: index, child: Text('p$index'));
            },
          ),
        ),
      );
      setInner(() {});
      await tester.pump();
      expect(_opacity(tester), 1);
    });

    testWidgets('移除动画时不建 Opacity 层', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const TabFade(index: 0, child: Text('p')),
          disableAnimations: true,
        ),
      );
      expect(find.byType(Opacity), findsNothing);
      expect(find.text('p'), findsOneWidget);
    });
  });
}
