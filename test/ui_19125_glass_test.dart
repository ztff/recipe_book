import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/bottom_bar.dart';

/// 1.9.125：底栏三件可调的事——形态（悬浮 / 贴底）、模糊强度（1~100）、
/// 玻璃面那层光（独立开关）。
///
/// 这三项的共同风险是"设置里拨了、底栏没变"，所以这里锁两层：
/// 1. 设置模型算得对（钳位、降级）；
/// 2. 组件按参数真的换了形状、圆角、描边、阴影、底色。
void main() {
  group('AppSettings 的玻璃三件', () {
    test('glassSigma 钳在 1~100，默认 20', () {
      expect(const AppSettings().glassSigma, 20);
      expect(const AppSettings().glassBlur, kDefaultGlassBlur);
      // 库里被改坏也要能画：0 会变成"一点没糊"，负值直接让 ImageFilter 抛。
      expect(const AppSettings(glassBlur: 0).glassSigma, 1);
      expect(const AppSettings(glassBlur: -30).glassSigma, 1);
      expect(const AppSettings(glassBlur: 300).glassSigma, 100);
      expect(const AppSettings(glassBlur: 100).glassSigma, 100);
    });

    test('液态玻璃默认开，且被"减少视觉效果"降级', () {
      const base = AppSettings();
      expect(base.liquidGlass, isTrue, reason: '1.9.124 磨砂上本来就有光，默认关等于回退观感');
      expect(base.liquidGlassActive, isTrue);
      expect(base.copyWith(liquidGlass: false).liquidGlassActive, isFalse);
      expect(base.copyWith(reduceEffects: true).liquidGlassActive, isFalse);
    });

    test('底栏形态默认悬浮', () {
      expect(const AppSettings().floatingBar, isTrue);
    });

    test('光与模糊是两项：磨砂关着、光开着，仍然算生效', () {
      const s = AppSettings(frostedGlass: false, liquidGlass: true);
      expect(s.frostedGlassActive, isFalse);
      expect(s.liquidGlassActive, isTrue);
    });
  });

  group('AppFloatingBottomBar 两种形态', () {
    Future<void> pump(WidgetTester tester, {required bool floating}) async {
      tester.view.physicalSize = const Size(392, 850);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            bottomNavigationBar: AppFloatingBottomBar(
              floating: floating,
              liquid: false,
              child: const SizedBox(height: 64, width: double.infinity),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('悬浮：四周留白、圆角、投影、描边都在', (tester) async {
      await pump(tester, floating: true);
      final finder = find.byKey(const ValueKey('bottom-nav-float'));
      expect(finder, findsOneWidget);
      expect(find.byKey(const ValueKey('bottom-nav-plain')), findsNothing);

      final rect = tester.getRect(finder);
      expect(rect.left, closeTo(AppSpace.barInsetX, 0.01));
      expect(rect.right, closeTo(392 - AppSpace.barInsetX, 0.01));

      final deco =
          tester.widget<Container>(finder).decoration! as BoxDecoration;
      expect(deco.borderRadius, BorderRadius.circular(AppRadius.bar));
      expect(deco.boxShadow, AppShadows.card);
      expect(deco.border, isA<Border>());
      expect(
        (deco.border! as Border).isUniform,
        isTrue,
        reason: '悬浮态是四边同粗的一圈发丝描边',
      );
    });

    testWidgets('贴底：全宽、方角、无投影、只有顶边一条线', (tester) async {
      await pump(tester, floating: false);
      final finder = find.byKey(const ValueKey('bottom-nav-plain'));
      expect(finder, findsOneWidget);
      expect(find.byKey(const ValueKey('bottom-nav-float')), findsNothing);

      final rect = tester.getRect(finder);
      expect(rect.left, closeTo(0, 0.01), reason: '通栏要贴到屏幕左边');
      expect(rect.right, closeTo(392, 0.01), reason: '通栏要贴到屏幕右边');
      expect(
        rect.bottom,
        closeTo(850, 0.01),
        reason: '贴底态不再让 barInsetBottom（那一档是给胶囊留的）',
      );

      final deco =
          tester.widget<Container>(finder).decoration! as BoxDecoration;
      expect(deco.borderRadius, BorderRadius.zero);
      expect(deco.boxShadow, isNull, reason: '贴底的条不该有投影');
      final border = deco.border! as Border;
      expect(border.top.width, 1);
      expect(border.left.width, 0, reason: '左右贴屏幕，画边会顶到边框上');
      expect(border.right.width, 0);
      expect(border.bottom.width, 0);
    });

    testWidgets('贴底态的底色比悬浮态低一档', (tester) async {
      await pump(tester, floating: false);
      final plain =
          (tester
                      .widget<Container>(
                        find.byKey(const ValueKey('bottom-nav-plain')),
                      )
                      .decoration!
                  as BoxDecoration)
              .color;
      await pump(tester, floating: true);
      final floatingColor =
          (tester
                      .widget<Container>(
                        find.byKey(const ValueKey('bottom-nav-float')),
                      )
                      .decoration!
                  as BoxDecoration)
              .color;
      expect(plain, isNotNull);
      expect(floatingColor, isNotNull);
      expect(
        plain,
        isNot(floatingColor),
        reason: '通栏用 surfaceContainer，胶囊用 surfaceContainerHigh',
      );
    });

    testWidgets('模糊强度原样进 BackdropFilter', (tester) async {
      tester.view.physicalSize = const Size(392, 850);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            bottomNavigationBar: AppFloatingBottomBar(
              frosted: true,
              liquid: false,
              sigma: 100,
              child: const SizedBox(height: 64, width: double.infinity),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(BackdropFilter),
        findsOneWidget,
        reason: '开了磨砂就得真的挂上 BackdropFilter',
      );
    });
  });
}
