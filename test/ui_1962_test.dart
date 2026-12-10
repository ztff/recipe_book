import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/main.dart' as app;

/// 1.9.62：清单页的橙色点从五处收到一处。
///
/// 改之前这一屏上焦糖色的东西有：本单标题（图标 + 字）、三个分组标题、
/// 每组勾完的小勾、右上「加一项」、右下「继续加菜」。信息、分类、动作
/// 全用同一个颜色喊，最该被看见的「继续加菜」反而被淹了。
///
/// 现在的分工：信息与分类用墨/灰，动作用墨，「继续加菜」那颗实底保留焦糖。
void main() {
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() => db.wipeAll());

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const ShoppingPage(),
      ),
    );
    await tester.pump();
  }

  testWidgets('分组标题是灰字，不是焦糖', (tester) async {
    db.replaceShopping([(name: '猪肋排', qty: 500, unit: '克', group: 0)]);
    await open(tester);

    final scheme = buildTheme(Brightness.light).colorScheme;
    final style = tester.widget<Text>(find.text('主料')).style;
    // ⚠️ 规格变更（1.9.124 批三 U16）：组间分割线删掉之后，组名要从
    // onSurfaceVariant 提到 onSurface 才扛得住分组（否则和勾完的条目同色，
    // 又是 1.7.42 那个「一片糊」）。这条仍然守「不是焦糖」这件事。
    expect(style?.color, scheme.onSurface);
    expect(style?.color, isNot(scheme.primary));
  });

  testWidgets('一组勾完的小勾也跟着灰，不再单独发亮', (tester) async {
    db.replaceShopping([(name: '猪肋排', qty: 500, unit: '克', group: 0)]);
    final id = db.shoppingItems().single.id;
    db.setShoppingChecked([id], true);
    await open(tester);

    final scheme = buildTheme(Brightness.light).colorScheme;
    final icon = tester.widget<Icon>(find.byIcon(Icons.check_circle));
    expect(icon.color, scheme.onSurfaceVariant);
    expect(icon.color, isNot(scheme.primary));
  });

  testWidgets('「加一项」是墨色按钮，颜色显式钉住', (tester) async {
    db.replaceShopping([(name: '生抽', qty: 3, unit: '汤匙', group: 2)]);
    await open(tester);

    final scheme = buildTheme(Brightness.light).colorScheme;
    final button = tester.widget<M3EButton>(
      find
          .ancestor(of: find.text('加一项'), matching: find.byType(M3EButton))
          .first,
    );
    final fg = button.decoration?.foregroundColor;
    expect(fg, isNotNull, reason: '不传色就会退回主题焦糖');
    expect(fg!.resolve({}), scheme.onSurface);
    expect(fg.resolve({}), isNot(scheme.primary));
  });
}
