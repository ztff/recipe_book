// 1.9.137：详情页打勾改成整行左滑——
// 点配图只放大；点正文不再打勾；左滑过阈值才打勾，再左滑取消，拖不够只回弹。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/step_swipe_toggle.dart';

void main() {
  late int id;

  setUpAll(() {
    app.appDb = AppDb.memory();
  });

  setUp(() {
    appSettings.value = const AppSettings();
    appImageDir = Directory.systemTemp.createTempSync('ui_19136_');
    File('D:/Documents/DoubaoWork/sp/recipe_book/test/fixtures/step_sample.png')
        .copySync(appImageDir.path + '/s1.png');
    app.appDb.wipeAll();
  });

  testWidgets('点配图只放大不打勾；点正文不打勾；左滑过阈值才打勾、再左滑取消', (tester) async {
    id = app.appDb.saveRecipe(
      RecipeDraft(
        name: '鱼香肉丝',
        ingredients: [DraftIngredient(name: '肉', qty: 1, unit: '克')],
        steps: [
          DraftStep(text: '切丝备用。', imagePath: 's1.png'),
          DraftStep(text: '下锅炒匀。'),
        ],
      ),
      'x',
    );
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: RecipeDetailPage(recipeId: id),
      ),
    );
    await tester.pumpAndSettle();

    final stepImage = find.byType(Image);
    expect(stepImage, findsOneWidget);
    expect(find.byType(StepSwipeToggle), findsNWidgets(2));

    // 点正文：不再打勾。
    await tester.tap(find.text('切丝备用。'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsNothing, reason: '点按已不再打勾');
    expect(find.text('左滑步骤可打勾'), findsOneWidget);

    // 点配图：弹大图，不打勾。
    final imageTap = tester.widget<GestureDetector>(
      find.ancestor(of: stepImage, matching: find.byType(GestureDetector)).first,
    );
    imageTap.onTap!();
    await tester.pumpAndSettle();
    expect(find.text('第 1 步'), findsOneWidget, reason: '点图弹出大图');
    expect(find.text('1/2'), findsNothing, reason: '点图不打勾');
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // 左滑 20dp（不到阈值 40）：回弹，不打勾。
    await tester.drag(find.text('切丝备用。'), const Offset(-20, 0));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsNothing, reason: '没拖够阈值不打勾');

    // 左滑 70dp：打勾。
    await tester.drag(find.text('切丝备用。'), const Offset(-70, 0));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    // 已勾状态下再左滑：取消。
    await tester.drag(find.text('切丝备用。'), const Offset(-70, 0));
    await tester.pumpAndSettle();
    expect(find.text('左滑步骤可打勾'), findsOneWidget);
    expect(find.text('1/2'), findsNothing);
  });
}