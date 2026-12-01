import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/stats/stats_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_controls.dart';

/// 1.9.69：重复与空位。
///
/// 1. 详情页的份量写了两遍：顶部胶囊一个、食材行右侧（还带 ±）一个，
///    改份量两个数字一起跳。删掉胶囊那份，份量只留在能改的地方。
/// 2. 统计页的空值拿 20 号的「—」占数字位：深色 135% 下三根长横读起来
///    像分隔线，还和真数字同一重量。空位改成 13 号灰字「暂无」。
void main() {
  setUpAll(() async {
    app.appDb = AppDb.memory();
    await ensureSeed(app.appDb);
    appImageDir = Directory.systemTemp.createTempSync('ui1969_');
  });
  setUp(() {
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pumpPage(
    WidgetTester tester,
    Widget page, {
    bool dark = true,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue =
        dark ? Brightness.dark : Brightness.light;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  final servingsText = find.byWidgetPredicate(
    (w) => w is Text && RegExp(r'^\d+ 人份$').hasMatch(w.data ?? ''),
  );

  testWidgets('详情页：份量只写一遍（食材行那个带 ± 的）', (tester) async {
    final id = app.appDb.queryRecipes().first.id;
    await pumpPage(tester, RecipeDetailPage(recipeId: id));
    expect(tester.takeException(), isNull);
    expect(
      servingsText,
      findsOneWidget,
      reason: '顶部胶囊和食材行都在写份量，一屏两个数字会一起跳',
    );
    // 留下的那个得是能改的：± 两个按钮还在。
    expect(find.byType(AppIconButton), findsWidgets);
  });

  testWidgets('统计页：空值是 13 号灰字「暂无」，不是 20 号的破折号', (tester) async {
    await pumpPage(tester, const StatsPage());
    expect(tester.takeException(), isNull);

    // 种子数据里 8 道菜、0 次记录：平均分 / 最常做 / 最近做 三格没数。
    expect(find.text('暂无'), findsNWidgets(3));
    expect(find.text('—'), findsNothing);

    final empty = tester.widget<Text>(find.text('暂无').first);
    final scheme = Theme.of(tester.element(find.text('暂无').first)).colorScheme;
    expect(empty.style!.fontSize, 13, reason: '空位不该占数字的字号');
    expect(empty.style!.color, scheme.onSurfaceVariant);
  });

  testWidgets('统计页：空位和有数的那格标签仍在同一条基线', (tester) async {
    await pumpPage(tester, const StatsPage());
    // 第二行：左边「做过的天」有数（0 天），右边「平均分」是空的。
    final filled = tester.getTopLeft(find.text('做过的天')).dy;
    final blank = tester.getTopLeft(find.text('平均分')).dy;
    expect((filled - blank).abs() < 0.5, isTrue,
        reason: '空值换成小字之后格高不能变，否则两列标签会错一行');
  });

  testWidgets('统计页：真有数的格还是 Title 20', (tester) async {
    await pumpPage(tester, const StatsPage());
    final numbers = tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => t.style?.fontSize == 20)
        .toList();
    expect(numbers, isNotEmpty, reason: '8 道 / 0 次 / 0 天 仍要按数字那一档排');
  });

  test('统计页里不再用破折号占位', () {
    final src = File('lib/features/stats/stats_page.dart').readAsStringSync();
    expect(src.contains("'—'"), isFalse,
        reason: '空值统一写「暂无」，别再用破折号占数字位');
  });
}
