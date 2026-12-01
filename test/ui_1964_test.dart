import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/main.dart' as app;

/// 1.9.64：编辑页的橙色点从五处收到一处。
///
/// 1.9.62 把七个页面的焦糖数了一遍，漏了编辑页——它是个长表单，一屏里
/// 「食材」图标、「整理」、「加一行」、「步骤」图标、「加一步」全是焦糖，
/// 加上顶栏「保存」共五处。信息、分类、动作、主按钮又用同一个颜色喊，
/// 和 1.9.61 / 1.9.62 修的是同一个毛病。
///
/// 现在的分工：分区图标灰、分区动作墨、顶栏「保存」保留焦糖。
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
      MaterialApp(theme: buildTheme(Brightness.light), home: const RecipeEditPage()),
    );
    await tester.pump();
  }

  Color? actionColor(WidgetTester tester, String label) {
    final button = tester.widget<M3EButton>(
      find.ancestor(of: find.text(label), matching: find.byType(M3EButton)).first,
    );
    return button.decoration?.foregroundColor?.resolve({});
  }

  testWidgets('分区图标是灰的，不再发橙', (tester) async {
    await open(tester);
    final scheme = buildTheme(Brightness.light).colorScheme;

    for (final icon in [Icons.egg_alt_outlined, Icons.format_list_numbered]) {
      final w = tester.widget<Icon>(find.byIcon(icon).first);
      expect(w.color, scheme.onSurfaceVariant);
      expect(w.color, isNot(scheme.primary));
    }
  });

  testWidgets('「整理」「加一行」「加一步」是墨色，颜色显式钉住', (tester) async {
    await open(tester);
    final scheme = buildTheme(Brightness.light).colorScheme;

    for (final label in ['整理', '加一行', '加一步']) {
      final c = actionColor(tester, label);
      expect(c, isNotNull, reason: '$label 不传色就会退回主题焦糖');
      expect(c, scheme.onSurface, reason: '$label 应该是墨色');
    }
  });

  testWidgets('「保存」还是焦糖：顶栏唯一的要你按的那个', (tester) async {
    await open(tester);
    final button = tester.widget<M3EButton>(
      find.ancestor(of: find.text('保存'), matching: find.byType(M3EButton)).first,
    );
    // 不覆盖前景色 = 走主题的 primary（焦糖）。显式钉住"没被顺手改成墨"。
    expect(button.decoration?.foregroundColor, isNull);
  });
}
