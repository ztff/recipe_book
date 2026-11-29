import 'dart:ui' show ImageFilter;

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/glass.dart';

/// 毛玻璃的降级路径要在组件层就锁住：
/// 设置里关掉「减少视觉效果」之后，树里必须一个 BackdropFilter 都不剩，
/// 否则旁路开关看起来能点、实际还在每帧重绘。
void main() {
  Future<void> pump(WidgetTester tester, {required bool reduce}) async {
    appSettings.value = AppSettings(reduceEffects: reduce);
    await tester.pumpWidget(
      Theme(
        data: buildTheme(Brightness.light),
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 200,
            height: 80,
            child: AppGlass(child: SizedBox.expand()),
          ),
        ),
      ),
    );
  }

  testWidgets('默认叠毛玻璃', (tester) async {
    await pump(tester, reduce: false);
    final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    expect(filter.filter, isA<ImageFilter>());
    expect(find.byType(ClipRRect), findsOneWidget);
  });

  testWidgets('减少视觉效果时不建 BackdropFilter', (tester) async {
    await pump(tester, reduce: true);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.widget<ColoredBox>(find.byType(ColoredBox)).color.a,
        greaterThan(0.95));
  });

  test('落库字段进了 copyWith', () {
    const base = AppSettings();
    expect(base.reduceEffects, isFalse);
    expect(base.copyWith(reduceEffects: true).reduceEffects, isTrue);
    // 不传的时候不能被顺手清掉
    expect(base.copyWith(reduceEffects: true).copyWith(keepAwake: true)
        .reduceEffects, isTrue);
  });
}
