import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/test_cover.dart';

import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/nav_intents.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/features/stats/stats_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/app_controls.dart';
import 'package:recipe_book/widgets/dashed_panel.dart';

/// 1.9.4 的四条界面硬伤。每一条都对应一次真机实测：
///
/// 1. 首页那颗扩展 FAB 实测 396×147px，常驻压住第三张卡的元信息右半截；
/// 2. 选菜网格的封面是 16:11，跟全站 16:9 不是同一个取景；
/// 3. 统计页零记录时一屏 900+px 纸面，只有一句话；
/// 4. 详情页头图写死 200dp，比 16:9 该有的 220.9dp 矮 9%。
void main() {
  RecipeDraft draft(String name, {String? image}) => RecipeDraft(
    name: name,
    ingredients: [DraftIngredient(name: '盐')],
    steps: [DraftStep(text: '做')],
    imagePath: image,
  );

  testWidgets('首页：记一道菜在顶栏，页面上没有悬浮按钮', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    appImageDir = Directory.systemTemp.createTempSync('ui194_list_');
    db.saveRecipe(draft('番茄牛腩汤', image: writeTestCover('a.png')), '');

    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();

    // 顶栏那个「+」在，而且带 tooltip（长按/读屏都能知道它是什么）
    expect(
      find.byWidgetPredicate((w) => w is AppIconButton && w.tooltip == '记一道菜'),
      findsOneWidget,
      reason: '顶栏应该有「记一道菜」图标按钮',
    );
    // Scaffold 上不能再挂 FAB：它压字的位置就是列表右下角
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(
      scaffold.floatingActionButton,
      isNull,
      reason: 'FAB 会常驻盖住最后一张卡的元信息，记菜改走顶栏',
    );
  });

  testWidgets('选菜网格：封面按 16:9，不再是 16:11', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    appImageDir = Directory.systemTemp.createTempSync('ui194_pick_');
    db.saveRecipe(draft('红烧排骨', image: writeTestCover('b.png')), '');
    db.saveRecipe(draft('可乐鸡翅', image: writeTestCover('c.png')), '');

    await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
    await tester.pumpAndSettle();

    final ratios = find.descendant(
      of: find.byType(GridView),
      matching: find.byType(AspectRatio),
    );
    expect(ratios, findsWidgets, reason: '选菜网格应该已经铺出来了');
    for (final e in ratios.evaluate()) {
      final ratio = (e.widget as AspectRatio).aspectRatio;
      expect(
        ratio,
        closeTo(kCoverAspect, 0.0001),
        reason: '同一张封面在选菜页和列表页必须同一个取景，实际 $ratio',
      );
    }
  });

  testWidgets('统计页空态：虚线引导卡 + 一键去做第一道菜', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    db.saveRecipe(draft('番茄牛腩汤'), '');

    final before = pickTabRequests.value;
    await tester.pumpWidget(const MaterialApp(home: StatsPage()));
    await tester.pumpAndSettle();

    expect(find.byType(DashedPanel), findsOneWidget, reason: '空态是一块虚线卡');
    // ⚠️ 规格变更（1.9.126 U20o）：卡标题从「还没有做过菜」改成「做完第一道就有数了」。
    // 矩阵第一行已经写着「0 次 · 做过」，标题再陈述一遍等于同一屏说两次。
    expect(find.text('做完第一道就有数了'), findsOneWidget);
    expect(find.text('去做第一道菜'), findsOneWidget);

    await tester.tap(find.text('去做第一道菜'));
    await tester.pumpAndSettle();
    expect(pickTabRequests.value, before + 1, reason: '按钮应该请 HomeShell 切到选菜页');
  });

  testWidgets('详情页头图：高度按 16:9 从屏宽反推（392.7dp → 220.9dp）', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    appImageDir = Directory.systemTemp.createTempSync('ui194_detail_');
    final id = db.saveRecipe(draft('葱油拌面', image: writeTestCover('d.png')), '');

    await tester.pumpWidget(MaterialApp(home: RecipeDetailPage(recipeId: id)));
    await tester.pumpAndSettle();

    // 头图是 Hero 里那张图，它铺满整条 header（顶栏 + 图）
    final hero = find.byType(Hero);
    expect(hero, findsOneWidget);
    final logicalWidth = 1080 / 2.75; // 392.7
    final expectedCover = logicalWidth / kCoverAspect; // 220.9
    final headerH = tester.getSize(hero).height;
    // 测试环境没有状态栏内边距，header = 56 顶栏 + 图高
    expect(
      headerH - 56,
      closeTo(expectedCover, 0.5),
      reason:
          '头图高应等于 屏宽÷16/9 = '
          '${expectedCover.toStringAsFixed(1)}dp，实际 '
          '${(headerH - 56).toStringAsFixed(1)}dp',
    );
  });
}
