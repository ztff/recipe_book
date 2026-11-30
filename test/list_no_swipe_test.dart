import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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
  /// 两道菜：带图的那道留在列表里当大图卡，不带图的那道会被推成「今天」。
  void seed() {
    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    addTearDown(() => appSettings.value = const AppSettings());
    appSettings.value = const AppSettings(defaultSort: 'name');
    // 卡片要拼图片路径，得有个能写的目录；文件本身可以不存在，
    // Image.file 的 errorBuilder 会退回占位块，卡还是那张卡。
    appImageDir = Directory.systemTemp.createTempSync('list_no_swipe_');
    db.saveRecipe(
      RecipeDraft(
        name: 'a拌面',
        ingredients: [DraftIngredient(name: '面')],
        steps: [DraftStep(text: '拌')],
        imagePath: 'fake_cover_a.jpg',
      ),
      '',
    );
    db.saveRecipe(
      RecipeDraft(
        name: 'z炖蛋',
        ingredients: [DraftIngredient(name: '蛋')],
        steps: [DraftStep(text: '蒸')],
      ),
      '',
    );
  }

  testWidgets('菜谱列表不接左滑，今日卡也没有「开始做」按钮', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    seed();
    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();

    expect(find.byType(RecipeCard), findsOneWidget, reason: '带图的菜走大图卡');
    expect(find.byType(SwipeActions), findsNothing,
        reason: '列表卡不接左滑：开始做回详情页，加购在长按，删除要确认');
    expect(find.text('开始做'), findsNothing,
        reason: '今日卡撤掉「开始做」，只留菜名 + 一句理由');
  });

  testWidgets('往左拖一张卡，拖完还是那张卡，不会冒出动作块', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    seed();
    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();

    final card = find.byType(RecipeCard);
    expect(card, findsOneWidget);
    final before = tester.getTopLeft(card);
    await tester.drag(card, const Offset(-140, 0));
    await tester.pumpAndSettle();

    expect(find.byType(SwipeActions), findsNothing);
    expect(tester.getTopLeft(find.byType(RecipeCard)), before,
        reason: '卡片本身不该被拖走');
  });
}
