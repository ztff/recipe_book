import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/features/recipes/step_crop_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/recipe_card.dart';
import 'package:recipe_book/widgets/today_card.dart';

/// 1.9.1：封面统一到 16:9。
///
/// 守的是同一个决定：**列表里的菜图不能比首页头牌还高**。
/// 之前列表卡是 4:3（352.7dp 宽 → 264.5dp 高），今日卡 16:9（198dp），
/// 层级是倒的，一屏只看得到 1.8 张卡。
void main() {
  testWidgets('图文卡的图高 = 卡宽 × 9/16，且和今日卡一样高', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final db = AppDb.memory();
    app.appDb = db;
    addTearDown(db.close);
    // 卡片要拼图片路径，得有个能写的目录；文件本身可以不存在，
    // Image.file 的 errorBuilder 会退回占位块，框的尺寸照旧。
    appImageDir = Directory.systemTemp.createTempSync('cover_aspect_');

    // 三道：最后存的那道（不带图）会被推成「今天」，剩下的带图菜留在列表里，
    // 于是同一屏里既有今日卡、又有图文卡，高低一比就出来
    db.saveRecipe(
      RecipeDraft(
        name: '番茄牛腩汤',
        ingredients: [DraftIngredient(name: '牛腩')],
        steps: [DraftStep(text: '炖')],
        imagePath: writeTestCover('a.png'),
      ),
      '',
    );
    db.saveRecipe(
      RecipeDraft(
        name: '红烧排骨',
        ingredients: [DraftIngredient(name: '排骨')],
        steps: [DraftStep(text: '烧')],
        imagePath: writeTestCover('b.png'),
      ),
      '',
    );
    db.saveRecipe(
      RecipeDraft(
        name: '可乐鸡翅',
        ingredients: [DraftIngredient(name: '鸡翅')],
        steps: [DraftStep(text: '焖')],
      ),
      '',
    );
    // 1.9.58：纸面版的今日卡不再按 16:9 定高，这条比高只对"有封面"那套成立。
    // 所以再存一道带图的当「今天」，让今日卡走图片版。
    db.saveRecipe(
      RecipeDraft(
        name: '蒜蓉西兰花',
        ingredients: [DraftIngredient(name: '西兰花')],
        steps: [DraftStep(text: '焯')],
        imagePath: writeTestCover('c.png'),
      ),
      '',
    );

    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();

    final cards = find.byType(RecipeCard);
    expect(cards, findsWidgets, reason: '带图的菜应该走大图卡');

    double? firstH;
    for (final e in cards.evaluate()) {
      final image = find.descendant(
        of: find.byWidget(e.widget),
        matching: find.byType(AspectRatio),
      );
      final size = tester.getSize(image);
      expect(
        size.height,
        closeTo(size.width / kCoverAspect, 0.5),
        reason: '图文卡的照片框必须是 16:9（实测 '
            '${size.width.toStringAsFixed(1)}×'
            '${size.height.toStringAsFixed(1)}dp）',
      );
      firstH ??= size.height;
    }
    final cardH = firstH!;

    final today = find.byType(TodayCard);
    expect(today, findsOneWidget);
    // 1.9.57：今日卡不再用 AspectRatio 定高（宽屏要封顶），卡面改成一个
    // 按宽度算高度的 SizedBox，量它本身。
    final todayImage = find.descendant(
      of: today,
      matching: find.byKey(const ValueKey('today-card-box')),
    );
    final todaySize = tester.getSize(todayImage);
    expect(
      todaySize.height,
      closeTo(cardH, 0.5),
      reason: '今日卡和列表卡同宽同比例，照片就该同高（今日 '
          '${todaySize.height.toStringAsFixed(1)}dp / 列表 '
          '${cardH.toStringAsFixed(1)}dp）',
    );
  });

  test('裁剪封面的默认框：宽铺满、高按 16:9 反推', () {
    // 1080 宽的机器，编辑区视口 392.7dp 宽、700dp 高
    const vw = 392.7;
    const vh = 700.0;
    // 4:3 的源图铺满宽度后高 294.5dp，比视口矮
    const displayH = vw * 3 / 4;
    final f = initialFrame(
      viewportWidth: vw,
      viewportHeight: vh,
      imageDisplayHeight: displayH,
      aspect: kCoverAspect,
    );
    expect(f.height, closeTo(220.9, 0.1));
    // 框要落在图里，不能掉到图片下沿之外的空白纸面
    expect(f.top, greaterThanOrEqualTo(0));
    expect(f.top + f.height, lessThanOrEqualTo(displayH + 0.01),
        reason: '框底超出图片下沿 = 用户看到半个框压在空白纸上');
    expect(f.top, closeTo((displayH - f.height) / 2, 0.01));

    // 步骤图不传比例：仍旧是视口四成，别被这次改动带跑
    final step = initialFrame(
      viewportWidth: vw,
      viewportHeight: vh,
      imageDisplayHeight: displayH,
      aspect: null,
    );
    expect(step.height, closeTo(280, 0.01));

    // 高度不够时收在视口 85%，不会顶出屏幕
    expect(
      initialFrameHeight(
        viewportWidth: vw,
        viewportHeight: 200,
        aspect: kCoverAspect,
      ),
      closeTo(170, 0.01),
    );
  });
}
