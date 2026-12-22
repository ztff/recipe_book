import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/features/settings/appearance_settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_controls.dart';

import 'support/test_cover.dart';

/// 1.9.132（B 批）：
/// ① 纯黑下开关开/关两态轨道不再一个色；
/// ② 外观页不再带「菜谱列表 → 默认排序」重复段；
/// ③ 编辑页点已选的封面图 / 步骤图，弹的是「调整这张图」而不是重新选图。
void main() {
  group('纯黑主题：开关轨道两态可分', () {
    test('纯黑深色：开/关轨道有专门色，亮度差拉得开', () {
      final t = buildExpressiveTheme(Brightness.dark, pureBlack: true);
      final sw = t.switchTheme;
      expect(sw.selectedTrackColor, const Color(0xFF6B5745));
      expect(sw.unselectedTrackColor, const Color(0xFF322B23));
      final a = sw.selectedTrackColor!.computeLuminance();
      final b = sw.unselectedTrackColor!.computeLuminance();
      final hi = a > b ? a : b;
      final lo = a > b ? b : a;
      expect((hi + 0.05) / (lo + 0.05), greaterThan(1.9),
          reason: '两态轨道亮度反差至少 1.9:1，肉眼才分得开');
    });

    test('暖褐深色与浅色：不覆写，仍走 M3E 默认', () {
      for (final t in [
        buildExpressiveTheme(Brightness.dark),
        buildExpressiveTheme(Brightness.light),
        buildExpressiveTheme(Brightness.light, pureBlack: true),
      ]) {
        expect(t.switchTheme.selectedTrackColor, isNull);
        expect(t.switchTheme.unselectedTrackColor, isNull);
      }
    });
  });

  testWidgets('外观页：只剩外观相关项，不再有菜谱列表 / 默认排序', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: AppearanceSettingsPage()));
    await tester.pumpAndSettle();
    expect(find.text('外观'), findsWidgets);
    expect(find.text('默认排序'), findsNothing);
    expect(find.text('菜谱列表'), findsNothing);
  });

  group('编辑页点图片 = 编辑当前图片', () {
    late int id;

    setUpAll(() {
      app.appDb = AppDb.memory();
      appImageDir = Directory.systemTemp.createTempSync('ui_19132_');
      final cover = writeTestCover('cover.png');
      final stepImg = writeTestCover('step.png');
      id = app.appDb.saveRecipe(
        RecipeDraft(
          name: '白切鸡',
          ingredients: [DraftIngredient(name: '鸡', qty: 1, unit: '只')],
          steps: [
            DraftStep(text: '浸熟', imagePath: stepImg),
            DraftStep(text: '斩件'),
          ],
          imagePath: cover,
        ),
        'baiqieji_b_' + DateTime.now().microsecondsSinceEpoch.toString(),
      );
    });

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: RecipeEditPage(recipeId: id)));
      await tester.pumpAndSettle();
    }

    testWidgets('封面有图时点封面：菜单第一项是「调整这张图」', (tester) async {
      await open(tester);
      final cover = find.byWidgetPredicate(
        (w) => w is AppTappable && w.semanticLabel == '换一张成品图',
      );
      expect(cover, findsOneWidget);
      await tester.ensureVisible(cover);
      await tester.pumpAndSettle();
      await tester.tap(cover, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('调整这张图'), findsOneWidget);
      expect(find.text('从相册/文件选'), findsOneWidget);
      expect(find.text('移除图片'), findsOneWidget);
    });

    testWidgets('步骤图有图时点步骤图：弹调整 / 换一张 / 移除图片', (tester) async {
      await open(tester);
      final step = find.byWidgetPredicate(
        (w) => w is AppTappable && w.semanticLabel == '调整这一步的配图',
      );
      expect(step, findsOneWidget);
      await tester.ensureVisible(step);
      await tester.pumpAndSettle();
      await tester.tap(step, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('调整这张图'), findsOneWidget);
      expect(find.text('换一张'), findsOneWidget);
      expect(find.text('移除图片'), findsOneWidget);
    });
  });
}