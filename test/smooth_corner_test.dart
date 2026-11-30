import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_fields.dart';
import 'package:recipe_book/widgets/smooth.dart';

/// 平滑圆角（1.8.94）落地的两条守卫：
/// 1. 输入框外壳真的换成了 `SmoothRectangleBorder`（不是被别处覆盖回圆弧）；
/// 2. `SmoothClip` 背后确实是 squircle 的裁切，而不是普通 ClipRRect。
void main() {
  setUp(() => appSettings.value = const AppSettings());

  Widget harness(Widget child) => Theme(
    data: buildTheme(Brightness.light),
    child: Directionality(textDirection: TextDirection.ltr, child: child),
  );

  testWidgets('输入框外壳用平滑圆角', (tester) async {
    await tester.pumpWidget(
      harness(
        const SizedBox(width: 320, child: AppTextField(hint: '搜菜名')),
      ),
    );
    await tester.pumpAndSettle();

    final decorations = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<ShapeDecoration>()
        .toList();
    expect(decorations, isNotEmpty);
    expect(decorations.first.shape, isA<SmoothRectangleBorder>());
  });

  testWidgets('SmoothClip 走 squircle 裁切', (tester) async {
    await tester.pumpWidget(
      harness(
        const SmoothClip(
          radius: 12,
          child: SizedBox(width: 40, height: 40),
        ),
      ),
    );
    expect(find.byType(ClipSmoothRect), findsOneWidget);
  });
}
