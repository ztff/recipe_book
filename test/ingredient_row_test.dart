import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/features/recipes/recipe_edit_widgets.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_fields.dart';

/// 1.8.6：135% 字号下用料行要拆成两行。
///
/// 拆之前实测：数量框只剩 58dp，「数量」两字被裁成空白槽；名称框被挤到
/// 60dp。这里用 RenderBox 的实际宽度盯着，避免以后有人把宽度调回去。
Widget _wrap(Widget child, {double textScale = 1.0}) => MaterialApp(
  theme: buildTheme(Brightness.light),
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: child)),
  ),
);

double _fieldWidth(WidgetTester tester, String hint) {
  final field = find.byWidgetPredicate(
    (w) => w is AppTextField && w.hint == hint,
  );
  expect(field, findsOneWidget);
  return tester.getSize(field).width;
}

void main() {
  testWidgets('100% 字号：一行放得下，名称和数量都有宽度', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrap(
        IngredientEditRow(
          value: IngEdit(),
          onPickGroup: () {},
          onPickUnit: () {},
          onRemove: () {},
          onClearLow: () {},
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    // 100% 下数量还是 58 宽的小格，够放下「数量」两字
    expect(_fieldWidth(tester, '数量'), greaterThan(50));
  });

  testWidgets('135% 字号：拆两行，数量框有足够宽度显示提示', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrap(
        IngredientEditRow(
          value: IngEdit(),
          onPickGroup: () {},
          onPickUnit: () {},
          onRemove: () {},
          onClearLow: () {},
        ),
        textScale: 1.35,
      ),
    );

    expect(tester.takeException(), isNull);
    final qty = _fieldWidth(tester, '数量');
    final name = _fieldWidth(tester, '名称');
    // 拆行之后数量框给到 96，名称仍然独占整行剩下的宽度
    expect(qty, greaterThanOrEqualTo(90));
    expect(name, greaterThanOrEqualTo(140));
  });
}
