import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/recipe_card.dart';
import 'package:recipe_book/widgets/today_card.dart';

import 'support/test_cover.dart';

/// 1.9.57：今日卡在宽屏下不再按 16:9 无限拉高。
///
/// 起因是给 README 重拍桌面截图：1440 的窗口里，`AspectRatio(kCoverAspect)`
/// 把这张卡算到 790 高——整屏只有它，一道菜都露不出来，读起来像一张放大的
/// 占位图。手机上 16:9 是对的（一张图铺满屏宽），错的是把这个比例一路带到宽屏。
///
/// 这版只动"高度怎么算"：手机不变，宽屏封顶 320。
void main() {
  RecipeRow addRecipe(AppDb db, String name, {String? cover}) {
    final id = db.saveRecipe(
      RecipeDraft(
        name: name,
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '随便做')],
        imagePath: cover,
      ),
      '',
    );
    return db.queryRecipes().firstWhere((r) => r.id == id);
  }

  group('todayCardHeight', () {
    test('手机宽度照旧走 16:9', () {
      // 392 逻辑宽 ≈ iPhone 15 Pro；430 ≈ Pro Max
      expect(todayCardHeight(392), closeTo(392 / kCoverAspect, 0.01));
      expect(todayCardHeight(430), closeTo(430 / kCoverAspect, 0.01));
      // 242 < 320，手机上永远碰不到上限
      expect(todayCardHeight(430), lessThan(kTodayCardMaxHeight));
    });

    test('宽屏一律封到 320', () {
      expect(todayCardHeight(1200), kTodayCardMaxHeight);
      expect(todayCardHeight(1440), kTodayCardMaxHeight);
      expect(todayCardHeight(2560), kTodayCardMaxHeight);
    });

    test('封顶点是连续的，不会在某个宽度突然掉一截', () {
      final edge = kTodayCardMaxHeight * kCoverAspect; // 568.9
      expect(todayCardHeight(edge - 0.5), lessThan(kTodayCardMaxHeight));
      expect(todayCardHeight(edge - 0.5), greaterThan(kTodayCardMaxHeight - 0.5));
      expect(todayCardHeight(edge), closeTo(kTodayCardMaxHeight, 0.001));
      expect(todayCardHeight(edge + 200), kTodayCardMaxHeight);
    });

    test('宽度拿不到时给上限，不给 0 / NaN', () {
      expect(todayCardHeight(0), kTodayCardMaxHeight);
      expect(todayCardHeight(double.infinity), kTodayCardMaxHeight);
      expect(todayCardHeight(double.nan), kTodayCardMaxHeight);
    });
  });

  group('卡片实测', () {
    testWidgets('360 宽还是 16:9，1920 宽封到 320', (tester) async {
      final db = AppDb.memory();
      app.appDb = db;
      addTearDown(db.close);
      addTearDown(() => appSettings.value = const AppSettings());
      // 量的是"有封面"那套皮肤：1.9.58 起纸面版不再走 16:9，这里换成真图。
      appImageDir = Directory.systemTemp.createTempSync('ui_1957_');
      final r = addRecipe(db, '蒸蛋', cover: writeTestCover('t.png'));

      Future<double> heightAt(double width) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TodayCard(recipe: r, reason: '还没做过', onOpen: () {}),
            ),
          ),
        );
        await tester.pump();
        return tester.getRect(find.byType(TodayCard)).height;
      }

      final phone = await heightAt(360);
      expect(phone, closeTo(360 / kCoverAspect, 24), reason: '手机照旧 16:9');

      final desktop = await heightAt(1920);
      expect(desktop, lessThanOrEqualTo(kTodayCardMaxHeight + 24));
      expect(
        desktop,
        lessThan(1920 / kCoverAspect - 100),
        reason: '1920 照 16:9 要 1080 高，必须被截住',
      );

      tester.view.reset();
    });

    testWidgets('1440×900 的桌面首屏：今日卡封顶，列表能露出来', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDb.memory();
      app.appDb = db;
      addTearDown(db.close);
      addTearDown(() => appSettings.value = const AppSettings());

      for (final name in ['葱油拌面', '番茄牛腩汤', '可乐鸡翅', '蒜蓉西兰花']) {
        addRecipe(db, name);
      }
      appSettings.value = const AppSettings(defaultSort: 'name');

      await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
      await tester.pumpAndSettle();

      final today = tester.getRect(find.byType(TodayCard));
      expect(
        today.height,
        lessThanOrEqualTo(kTodayCardMaxHeight + 24),
        reason: '宽屏照 16:9 会算到 790，首屏就只剩这张卡',
      );

      // 列表里至少有一行起点落在首屏内（900 高）
      final rows = <double>[
        for (final w in tester.widgetList<RecipeListRow>(
          find.byType(RecipeListRow),
        ))
          tester.getTopLeft(find.byWidget(w)).dy,
        for (final w in tester.widgetList<DishPlaceholderCard>(
        find.byType(DishPlaceholderCard),
      ))
        tester.getTopLeft(find.byWidget(w)).dy,
      for (final w in tester.widgetList<RecipeCard>(
          find.byType(RecipeCard),
        ))
          tester.getTopLeft(find.byWidget(w)).dy,
        for (final w in tester.widgetList<RecipeCompactTile>(
          find.byType(RecipeCompactTile),
        ))
          tester.getTopLeft(find.byWidget(w)).dy,
      ];
      expect(rows, isNotEmpty);
      expect(
        rows.where((dy) => dy < 900).length,
        greaterThanOrEqualTo(2),
        reason: '宽屏首屏至少露出两道菜，才像个列表页',
      );
    });
  });
}
