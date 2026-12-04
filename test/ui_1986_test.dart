import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/motion.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/staggered_enter.dart';

/// 1.9.86：进场换成"先实体化、再落定"。
///
/// 1.9.82 之前进场是淡入 + 上移 12，两个属性共用一条 `easeOutCubic`：
/// 位移到 80% 就停了，透明度还在往后补，最后 20% 是"停住显影"，看起来
/// 像先卡一下。这一版把一条时间轴拆成两条曲线（不是叠两层动画）：
///
/// - 透明度走 `standard`，剩余时长的 70% 处就到 1；
/// - 位移走 `slide`（M3 emphasized decelerate），尾巴拖满。
///
/// 这里钉四件事：关动效要真的不动、错峰还生效、透明度先收口而位移仍在
/// 走、播完两样都归位。
void main() {
  Widget host(Widget child, {bool disableAnimations = false}) {
    return MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(body: Center(child: child)),
      ),
    );
  }

  // 必须在 StaggeredEnter 子树里找：Scaffold / Material 自己也会塞 Transform，
  // 用全局 find 会抓到别人的。
  final scope = find.byType(StaggeredEnter);

  double translateY(WidgetTester tester) {
    final transform = tester.widget<Transform>(
      find.descendant(of: scope, matching: find.byType(Transform)).first,
    );
    return transform.transform.storage[13];
  }

  double opacityOf(WidgetTester tester) => tester
      .widget<Opacity>(find.descendant(of: scope, matching: find.byType(Opacity)).first)
      .opacity;

  group('关掉动效就真的不动', () {
    testWidgets('系统「移除动画」打开：直接返回 child，不套 Opacity', (tester) async {
      await tester.pumpWidget(
        host(
          const StaggeredEnter(index: 0, child: SizedBox(width: 10, height: 10)),
          disableAnimations: true,
        ),
      );
      await tester.pump();
      expect(find.descendant(of: scope, matching: find.byType(Opacity)), findsNothing);
      expect(find.descendant(of: scope, matching: find.byType(Transform)), findsNothing);
    });

    testWidgets('enabled=false（首屏之外的行）：同样不套动画', (tester) async {
      await tester.pumpWidget(
        host(
          const StaggeredEnter(
            index: 0,
            enabled: false,
            child: SizedBox(width: 10, height: 10),
          ),
        ),
      );
      await tester.pump();
      expect(find.descendant(of: scope, matching: find.byType(Opacity)), findsNothing);
      expect(find.descendant(of: scope, matching: find.byType(Transform)), findsNothing);
    });
  });

  group('一条时间轴，两条曲线', () {
    testWidgets('透明度在剩余时长 70% 处已到 1，位移还在走', (tester) async {
      await tester.pumpWidget(
        host(const StaggeredEnter(child: SizedBox(width: 10, height: 10))),
      );
      // 总时长 220ms，走到 72%（约 158ms）
      await tester.pump(const Duration(milliseconds: 158));

      expect(
        opacityOf(tester),
        1.0,
        reason: '透明度要比位移早收口，否则落位时还在显影',
      );
      expect(
        translateY(tester),
        greaterThan(0.05),
        reason: '透明度满了位移还该剩一点点，这一小段就是"落定"',
      );
    });

    testWidgets('播完：透明度 1、位移归零，不会留下残影', (tester) async {
      await tester.pumpWidget(
        host(const StaggeredEnter(child: SizedBox(width: 10, height: 10))),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(opacityOf(tester), 1.0);
      expect(translateY(tester), closeTo(0, 0.001));
    });

    testWidgets('错峰仍生效：第 3 项在 40ms 时还没起步', (tester) async {
      await tester.pumpWidget(
        host(const StaggeredEnter(index: 2, child: SizedBox(width: 10, height: 10))),
      );
      // index 2 → 延迟 80ms，此刻应停在起点（透明 0、上移 12）
      await tester.pump(const Duration(milliseconds: 60));
      expect(opacityOf(tester), closeTo(0, 0.001));
      expect(translateY(tester), closeTo(12, 0.001));
    });
  });

  group('曲线本身', () {
    test('slide 前段更急：t=0.5 时已走完 95%，standard 只到 87%', () {
      expect(AppMotion.slide.transform(0.5), greaterThan(AppMotion.standard.transform(0.5)));
      expect(AppMotion.slide.transform(0.5), greaterThan(0.94));
      expect(AppMotion.standard.transform(0.5), closeTo(0.875, 0.001));
    });

    test('两端收敛：0 起步、1 收住，不越界', () {
      expect(AppMotion.slide.transform(0), closeTo(0, 0.001));
      expect(AppMotion.slide.transform(1), closeTo(1, 0.001));
    });
  });
}

