import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.120（U17 路线 A）：主题色真的能换。
///
/// 1.9.120 之前 `primary` 是写死的焦糖 `#B0561F` / `#F0A46A`，外观页六个色点
/// 只换圆点里的勾，页面一动不动。这个文件钉住"种子真的决定强调色"，
/// 同时钉住三条不该被顺手放开的边界：
///
/// 1. **只有色相跟着走**：饱和度 `[0.52, 0.64]`、明度浅 `.42` / 深 `.70`，
///    六个种子出来深浅一致，不会一支偏艳一支偏灰；
/// 2. **纸面和墨不跟种子走**：那些值是一整轮对比度校准的结果；
/// 3. **选中态永远不用强调色**：`primaryContainer` 六个种子同值。
void main() {
  final seeds = kSeedColors.map((e) => e.$1).toList();

  /// WCAG 对比度。
  double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  group('强调色：六颗种子给出六支不同的色', () {
    test('同一个亮度下，六个 primary 两两不同', () {
      for (final brightness in Brightness.values) {
        final primaries = {
          for (final seed in seeds) appColorScheme(brightness, seed).primary,
        };
        expect(
          primaries.length,
          seeds.length,
          reason: '$brightness：六个种子必须给出六个不同的 primary，'
              '否则外观页那个色点等于装饰',
        );
      }
    });

    test('换种子，theme 的 primary 真的跟着变（不是只换圆点里的勾）', () {
      final a = buildTheme(Brightness.dark, seed: seeds[0])
          .colorScheme
          .primary;
      final b = buildTheme(Brightness.dark, seed: seeds[1])
          .colorScheme
          .primary;
      expect(a, isNot(b));
      // 也不再是那对写死的焦糖。
      expect(a, isNot(const Color(0xFFF0A46A)));
      expect(
        buildTheme(Brightness.light, seed: seeds[0]).colorScheme.primary,
        isNot(const Color(0xFFB0561F)),
      );
    });

    test('主色取的是种子的色相，不是随便一支别的颜色', () {
      for (final seed in seeds) {
        final want = HSLColor.fromColor(seed).hue;
        for (final brightness in Brightness.values) {
          final got = HSLColor.fromColor(
            appColorScheme(brightness, seed).primary,
          ).hue;
          // HSV/HSL 在灰度附近色相会飘，六个种子都不是灰，容差取 3°。
          expect(
            (got - want).abs() < 3 || (got - want).abs() > 357,
            isTrue,
            reason: '种子色相 $want，主色色相 $got',
          );
        }
      }
    });
  });

  group('强调色：深浅收进同一档', () {
    test('相对亮度浅色 ≈ .16、深色 ≈ .46（原焦糖的重量）', () {
      for (final seed in seeds) {
        final light = appColorScheme(Brightness.light, seed).primary;
        final dark = appColorScheme(Brightness.dark, seed).primary;
        expect(light.computeLuminance(), closeTo(0.16, 0.01));
        expect(dark.computeLuminance(), closeTo(0.46, 0.01));
      }
    });

    test('饱和度收在 [.52, .64]，不会有一支特别艳', () {
      for (final seed in seeds) {
        for (final brightness in Brightness.values) {
          final s = HSLColor.fromColor(
            appColorScheme(brightness, seed).primary,
          ).saturation;
          expect(s, greaterThanOrEqualTo(0.51));
          expect(s, lessThanOrEqualTo(0.66));
        }
      }
    });
  });

  group('强调色上的字：对比度过正文那道线', () {
    test('六个种子 × 深浅两态，onPrimary 对比度 ≥ 4.5:1', () {
      for (final seed in seeds) {
        for (final brightness in Brightness.values) {
          final s = appColorScheme(brightness, seed);
          final ratio = contrast(s.primary, s.onPrimary);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason: '种子 $seed / $brightness 只有 ${ratio.toStringAsFixed(2)}:1',
          );
        }
      }
    });
  });

  group('不该跟着种子动的东西', () {
    test('纸面 / 墨 / 线六个种子同值（1.8.7 校准的那一套）', () {
      for (final brightness in Brightness.values) {
        final first = appColorScheme(brightness, seeds.first);
        for (final seed in seeds.skip(1)) {
          final s = appColorScheme(brightness, seed);
          expect(s.surface, first.surface);
          expect(s.surfaceContainerLow, first.surfaceContainerLow);
          expect(s.surfaceContainerHighest, first.surfaceContainerHighest);
          expect(s.onSurface, first.onSurface);
          expect(s.onSurfaceVariant, first.onSurfaceVariant);
          expect(s.outlineVariant, first.outlineVariant);
        }
      }
    });

    test('选中态永远是墨容器，六个种子同值（强调色不进容器）', () {
      for (final brightness in Brightness.values) {
        final first = appColorScheme(brightness, seeds.first);
        for (final seed in seeds) {
          final s = appColorScheme(brightness, seed);
          expect(s.primaryContainer, first.primaryContainer);
          expect(s.secondaryContainer, first.secondaryContainer);
          expect(s.onPrimaryContainer, first.onPrimaryContainer);
        }
      }
      // 深色下容器是那档暖灰，不是近白的 onSurface。
      final dark = appColorScheme(Brightness.dark, seeds.first);
      expect(dark.primaryContainer, const Color(0xFF453930));
      expect(dark.primaryContainer, isNot(dark.onSurface));
    });
  });

  group('缓存：按（亮度, 种子）分开', () {
    test('同参复用同一对象，换种子/换亮度各自独立', () {
      final a1 = appColorScheme(Brightness.dark, seeds[0]);
      final a2 = appColorScheme(Brightness.dark, seeds[0]);
      final b = appColorScheme(Brightness.dark, seeds[1]);
      final c = appColorScheme(Brightness.light, seeds[0]);
      expect(identical(a1, a2), isTrue, reason: '同参应命中缓存');
      expect(identical(a1, b), isFalse);
      expect(identical(a1, c), isFalse);
      expect(a1.primary, isNot(b.primary));
    });
  });
}
