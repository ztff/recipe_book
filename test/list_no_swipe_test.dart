import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/recipe_card.dart';
import 'package:recipe_book/widgets/swipe_actions.dart';

/// 1.9.2：首页不再有任何藏在手势里的动作。
///
/// 这两条断言看着像"记录现状"，实际拦的是回归——`SwipeActions` 是个很容易被
/// 顺手加回去的组件（清单行还在用它，改列表页时很可能整段复制过来）。
/// 一旦有人给它接上新动作，这里立刻红，逼着先想清楚"这个动作值不值得藏"。
void main() {
  /// 三道都有图：今日卡拿走一道，列表里还剩两张——不依赖"今天推哪道"。
  ///
  /// （内存库在同一个测试进程里是复用的，上一用例做过的菜会留在库里，
  /// 今日卡推谁不能预设，所以只断言"还有卡"而不是"某一张卡"。）
  void seed() {
    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    addTearDown(() => appSettings.value = const AppSettings());
    appSettings.value = const AppSettings(defaultSort: 'name');
    appImageDir = Directory.systemTemp.createTempSync('list_no_swipe_');
    for (final name in ['a拌面', 'b牛腩', 'c鸡翅']) {
      db.saveRecipe(
        RecipeDraft(
          name: name,
          ingredients: [DraftIngredient(name: '盐')],
          steps: [DraftStep(text: '随便做')],
          imagePath: writeTestCover('cover.png'),
        ),
        '',
      );
    }
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();
  }

  testWidgets('菜谱列表不接左滑，卡片上也没有「开始做」按钮', (tester) async {
    seed();
    await open(tester);

    expect(find.byType(RecipeCard), findsWidgets, reason: '有图的菜走大图卡');
    expect(find.byType(SwipeActions), findsNothing,
        reason: '列表卡不接左滑：开始做在长按菜单里，删除要确认');
    expect(find.text('开始做'), findsNothing,
        reason: '卡片上不摆常驻按钮；长按菜单里的那个只有弹层打开时才在');
  });

  testWidgets('往左拖一张卡，拖完还是那张卡，不会冒出动作块', (tester) async {
    seed();
    await open(tester);

    final card = find.byType(RecipeCard).first;
    final before = tester.getTopLeft(card);
    await tester.drag(card, const Offset(-140, 0));
    await tester.pumpAndSettle();

    expect(find.byType(SwipeActions), findsNothing);
    expect(tester.getTopLeft(card), before, reason: '卡片本身不该被拖走');
  });
}
