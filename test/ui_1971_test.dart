import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_controls.dart';

/// 1.9.71：份量 ± 真的点得到。
///
/// M3E 的 xs 图标按钮视觉 32 就是点击区，`inflateHitTarget` 只放大外层
/// SizedBox（1.9.70 量过）。备菜时手上拿着东西，这里是最需要点得准的地方，
/// 所以换成自绘的 48 点击区：图标仍是 20，视觉不变。
void main() {
  late AppDb db;
  late int base;

  setUpAll(() async {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1971_');
    await ensureSeed(db);
  });
  setUp(() {
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final r = db.queryRecipes().first;
    base = r.servings;
    await tester.pumpWidget(MaterialApp(home: RecipeDetailPage(recipeId: r.id)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Finder step(String label) => find.byWidgetPredicate(
        (w) => w is AppTappable && w.semanticLabel == label,
      );

  testWidgets('两个圆圈的点按区是 48，图标还是 20', (tester) async {
    await open(tester);

    for (final label in <String>['减少份量', '增加份量']) {
      final size = tester.getSize(step(label));
      expect(size.width >= 47.5 && size.height >= 47.5, isTrue,
          reason: label + ' 的点按区是 ${size.width}×${size.height}，'
              '低于 48dp 的触控地板');
    }

    final icon = tester.widget<Icon>(find.byIcon(Icons.add_circle_outline));
    expect(icon.size, 20, reason: '点按区放大，视觉不该跟着变大');
  });

  testWidgets('点在图标外、48 框里，也算点到', (tester) async {
    await open(tester);
    expect(find.text(base.toString() + ' 人份'), findsWidgets);

    // 旧的 32 点击区只到中心外 16；这里点中心外 20、20，正好在两者之间。
    final center = tester.getCenter(step('增加份量'));
    await tester.tapAt(center + const Offset(20, 20));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text((base + 1).toString() + ' 人份'), findsWidgets,
        reason: '点在 48 框的角落也该加一份');
  });

  testWidgets('减到最小之后那个点变淡', (tester) async {
    await open(tester);
    final scheme = Theme.of(tester.element(step('减少份量'))).colorScheme;
    expect(
      tester.widget<Icon>(find.byIcon(Icons.remove_circle_outline)).color,
      scheme.onSurfaceVariant,
    );

    for (var i = 1; i < base; i++) {
      await tester.tap(step('减少份量'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('1 人份'), findsWidgets);

    final disabled =
        tester.widget<Icon>(find.byIcon(Icons.remove_circle_outline));
    expect(disabled.color!.a < 0.5, isTrue, reason: '到下限后要淡下去');
  });
}
