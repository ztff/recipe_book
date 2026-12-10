import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/bottom_bar.dart';

/// 1.9.120（U19a 纯黑纸 + U19d 半透毛玻璃）。
///
/// 这一版只做四项里的两项：纯黑底、半透毛玻璃。动态取色（U19b）和液体玻璃
/// （U19c）没获批，这里一行不涉及。
///
/// 钉的东西：
/// 1. 纯黑只在深色成立，浅色传了也不生效（外观页那行副标题就是这么写的）；
/// 2. 纯黑下卡片仍能分层——`#17140F` 对黑 1.12:1，加上描边才读得出边界；
/// 3. 磨砂是"模糊在下、半透明色在上"，Container 自己那层底色必须让开，
///    否则模糊结果被不透明色盖掉，看着像开关没生效；
/// 4. 磨砂被"减少视觉效果"压住时必须是纯色，不能只是变淡。
void main() {
  double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  group('U19a 纯黑纸', () {
    test('深色 + 纯黑：底是真黑 #000000', () {
      final s = appColorScheme(Brightness.dark, kSeedColors.first.$1, pureBlack: true);
      expect(s.surface, const Color(0xFF000000));
      expect(s.surface.computeLuminance(), 0.0);
    });

    test('深色不带纯黑：仍是暖褐纸，没被污染', () {
      final s = appColorScheme(Brightness.dark, kSeedColors.first.$1);
      expect(s.surface, const Color(0xFF14100C));
    });

    test('浅色传了纯黑也不生效：还是暖白纸', () {
      final plain = appColorScheme(Brightness.light, kSeedColors.first.$1);
      final asked = appColorScheme(
        Brightness.light,
        kSeedColors.first.$1,
        pureBlack: true,
      );
      expect(asked.surface, plain.surface);
      expect(asked.surface, const Color(0xFFFFFCF8));
    });

    test('纯黑下卡片能分层：low 比底亮，描边还在', () {
      final dark = appColorScheme(
        Brightness.dark,
        kSeedColors.first.$1,
        pureBlack: true,
      );
      final card = cardSurface(dark, Brightness.dark);
      expect(card, const Color(0xFF17140F));
      expect(
        card.computeLuminance(),
        greaterThan(dark.surface.computeLuminance()),
      );
      expect(dark.outlineVariant, isNot(dark.surface));
      // 卡片对底至少 1.1:1——低于这个数，黑底上的卡片就"消失"了。
      expect(contrast(card, dark.surface), greaterThanOrEqualTo(1.1));
    });

    test('纯黑下正文对比度过线', () {
      final s = appColorScheme(
        Brightness.dark,
        kSeedColors.first.$1,
        pureBlack: true,
      );
      expect(contrast(s.onSurface, s.surface), greaterThanOrEqualTo(4.5));
      expect(contrast(s.onSurfaceVariant, s.surface), greaterThanOrEqualTo(4.5));
    });

    test('六颗种子在纯黑下都成立（不是只对橙色调过）', () {
      for (final seed in kSeedColors) {
        final s = appColorScheme(Brightness.dark, seed.$1, pureBlack: true);
        expect(s.surface, const Color(0xFF000000));
        expect(contrast(s.onSurface, s.surface), greaterThanOrEqualTo(4.5));
        expect(contrast(s.primary, s.surface), greaterThanOrEqualTo(4.5));
      }
    });

    test('缓存按 pureBlack 分开：切开关不会拿到旧色板', () {
      final warm = appColorScheme(Brightness.dark, kSeedColors.first.$1);
      final black = appColorScheme(
        Brightness.dark,
        kSeedColors.first.$1,
        pureBlack: true,
      );
      expect(identical(warm, black), isFalse);
      expect(warm.surface, isNot(black.surface));
    });
  });

  group('U19d 磨砂：模糊在下、半透明色在上', () {
    Widget host(Widget child) => MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(bottomNavigationBar: child),
        );

    testWidgets('关着：纯色底、没有 BackdropFilter', (tester) async {
      await tester.pumpWidget(
        host(const AppFloatingBottomBar(child: SizedBox(height: 72))),
      );
      await tester.pump();

      final box = tester.widget<Container>(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      final deco = box.decoration! as BoxDecoration;
      expect(deco.color, buildTheme(Brightness.dark).colorScheme.surfaceContainerHigh);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(deco.boxShadow, AppShadows.card, reason: '阴影两条路都要有');
    });

    testWidgets('开着：有 BackdropFilter，胶囊自己不铺不透明色', (tester) async {
      await tester.pumpWidget(
        host(
          const AppFloatingBottomBar(
            frosted: true,
            child: SizedBox(height: 72),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(BackdropFilter), findsOneWidget);
      final box = tester.widget<Container>(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      final deco = box.decoration! as BoxDecoration;
      expect(
        deco.color,
        isNull,
        reason: '这一层若铺不透明色，模糊结果会被完全盖掉',
      );
      final tint = tester.widget<ColoredBox>(
        find.descendant(
          of: find.byKey(const ValueKey('bottom-nav-float')),
          matching: find.byType(ColoredBox),
        ),
      );
      expect(tint.color.a, closeTo(0.70, 0.01));
      expect(
        tint.color.withValues(alpha: 1),
        buildTheme(Brightness.dark).colorScheme.surfaceContainerHigh,
        reason: '半透明色应该就是那一档底色的 70%',
      );
    });

    testWidgets('几何与圆角不因磨砂变化', (tester) async {
      tester.view.physicalSize = const Size(392, 850);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        host(
          const AppFloatingBottomBar(
            frosted: true,
            child: SizedBox(height: 72),
          ),
        ),
      );
      await tester.pump();

      final rect = tester.getRect(find.byKey(const ValueKey('bottom-nav-float')));
      expect(rect.left, closeTo(AppSpace.barInsetX, 0.01));
      expect(rect.right, closeTo(392 - AppSpace.barInsetX, 0.01));
      final box = tester.widget<Container>(
        find.byKey(const ValueKey('bottom-nav-float')),
      );
      final deco = box.decoration! as BoxDecoration;
      expect(
        (deco.borderRadius! as BorderRadius).topLeft.x,
        closeTo(AppRadius.bar, 0.01),
      );
    });
  });

  group('设置层：两个开关的语义', () {
    test('frostedGlassActive 被"减少视觉效果"压住', () {
      const on = AppSettings(frostedGlass: true);
      expect(on.frostedGlassActive, isTrue);
      expect(
        on.copyWith(reduceEffects: true).frostedGlassActive,
        isFalse,
        reason: '降级要退成纯色，不能只是"淡一点"',
      );
      expect(const AppSettings().frostedGlassActive, isFalse);
    });

    test('pureBlackFor 只认深色', () {
      const on = AppSettings(pureBlack: true);
      expect(on.pureBlackFor(Brightness.dark), isTrue);
      expect(on.pureBlackFor(Brightness.light), isFalse);
      expect(const AppSettings().pureBlackFor(Brightness.dark), isFalse);
    });

    test('copyWith 不带这两个字段时保持原值', () {
      const base = AppSettings(pureBlack: true, frostedGlass: true);
      final next = base.copyWith(textScale: 1.2);
      expect(next.pureBlack, isTrue);
      expect(next.frostedGlass, isTrue);
      expect(next.textScale, 1.2);
    });
  });
}
