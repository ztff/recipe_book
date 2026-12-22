import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';

import 'dart:io';

import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/cook/cook_mode_page.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/main.dart' as app;

/// 1.9.42 的两处观感修补（体检方案 §4 的两个"随时可插"小项）。
void main() {
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() {
    db.wipeAll();
    appImageDir = Directory.systemTemp.createTempSync('ui1942_');
  });

  Finder scrims() => find.byWidgetPredicate((w) {
        if (w is! Container) return false;
        final d = w.decoration;
        return d is BoxDecoration && d.shape == BoxShape.circle;
      });

  testWidgets('详情页顶栏三个图标各有一层 40dp 圆底', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final id = db.saveRecipe(
      RecipeDraft(
        name: '白灼虾',
        ingredients: [DraftIngredient(name: '虾', qty: 500, unit: '克')],
        // 步骤要够多，页面才滚得动、顶栏才收得起来（短页最多收几十像素）
        steps: [for (var i = 0; i < 12; i++) DraftStep(text: '第 ${i + 1} 步')],
        imagePath: writeTestCover('x.png'),
      ),
      'baizhuoxia',
    );

    await tester.pumpWidget(MaterialApp(home: RecipeDetailPage(recipeId: id)));
    await tester.pumpAndSettle();

    expect(
      scrims(),
      findsNWidgets(3),
      reason:
          '返回/编辑/更多各一层，压图上的白图标才不糊。'
          '1.9.127 从四层收到三层：分享和删除并进了那颗「更多」，'
          '为的是把标题的宽度还回来',
    );
    for (final e in scrims().evaluate()) {
      expect(tester.getSize(find.byWidget(e.widget)).width, 40);
    }

    // 收起封面之后底下已经是实底面色，圆底必须退场，否则就是四个灰饼
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(scrims(), findsNothing, reason: '收到实底顶栏后圆底应完全淡出');
  });

  testWidgets('135% 字号下，烹饪页「上一步 / 下一步」等高', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final id = db.saveRecipe(
      RecipeDraft(
        name: '番茄炒蛋',
        ingredients: [
          DraftIngredient(name: '番茄', qty: 2, unit: '个'),
          DraftIngredient(name: '鸡蛋', qty: 3, unit: '个'),
        ],
        steps: [
          DraftStep(text: '鸡蛋打散，加一小撮盐'),
          DraftStep(text: '番茄切块，中火炒出汁'),
          DraftStep(text: '倒回鸡蛋，翻两下就关火'),
        ],
      ),
      'fanqiechaodan',
    );

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.35)),
        child: MaterialApp(home: CookModePage(detail: db.detail(id)!)),
      ),
    );
    await tester.pumpAndSettle();

    // 第二步才有「上一步」，第一步那颗是 disabled 但同样要比高
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();

    // 两个按钮都是 App*Button.icon 产出的私有 _AppIconButton，
    // 直接按类型取不到，只能按 runtimeType 捞、再用位置筛出底部那一排。
    final barButtons = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_AppIconButton',
    );
    final rects = barButtons
        .evaluate()
        .map((e) => tester.getRect(find.byWidget(e.widget)))
        .where((r) => r.top > 600)
        .toList();
    expect(rects.length, 2, reason: '底部应该正好两个按钮');
    expect(
      rects[0].height,
      closeTo(rects[1].height, 0.5),
      reason: '描边按钮 ${rects[0].height}dp vs 实底按钮 ${rects[1].height}dp，'
          '135% 字号下不能差 2dp',
    );
  });
}
