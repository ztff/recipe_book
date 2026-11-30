import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/paper_texture.dart';

/// 纸纤维（1.8.95）的两条守卫：
/// 1. 测试环境没有 shader bundle，`FragmentProgram.fromAsset` 会失败——
///    这时纸纹必须静默退回点阵，界面不能变空、不能抛；
/// 2. 纸纹只挂一层 `CustomPaint`，别哪天有人在里面又套一个 painter。
void main() {
  Widget harness(Widget child) => Theme(
    data: buildTheme(Brightness.light),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(width: 360, height: 640, child: child),
    ),
  );

  testWidgets('拿不到 shader 也不崩、不退成纯色', (tester) async {
    await tester.pumpWidget(harness(const PaperTexture()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    // 底色还在。
    final box = tester.widget<ColoredBox>(find.byType(ColoredBox).first);
    expect(box.color, buildTheme(Brightness.light).colorScheme.surface);

    // 兜底的点阵画家仍然挂上去了（CustomPaint 存在即说明没退成空)。
    expect(
      find.descendant(
        of: find.byType(PaperTexture),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
  });

  testWidgets('纸纹只有一层绘制', (tester) async {
    await tester.pumpWidget(harness(const PaperTexture()));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(PaperTexture),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
  });
}
