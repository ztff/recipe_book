import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/dashed_panel.dart';
import 'package:recipe_book/widgets/recipe_card.dart';
import 'package:recipe_book/widgets/today_card.dart';

/// 1.9.45：把「没封面」这件事在三个地方各收一次口。
///
/// 5.2 大图卡的胶囊挪到封面右上角（卡高恒定）
/// 5.3 今日卡没封面时换纸面版（不再灰底白字）
/// 5.4 选菜网格的无图格改虚线框 + 相机（不再整块米色）
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1945_');
    addTearDown(() => appSettings.value = const AppSettings());
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings(defaultSort: 'name');
  });

  RecipeRow add(String name, {String? cover}) {
    final id = db.saveRecipe(
      RecipeDraft(
        name: name,
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '随便做')],
        imagePath: cover == null ? null : writeTestCover(cover),
      ),
      '',
    );
    return db.queryRecipes().firstWhere((r) => r.id == id);
  }

  testWidgets('有胶囊 / 没胶囊的大图卡一样高，且胶囊压在封面上', (tester) async {
    final cooked = add('a可乐鸡翅', cover: 'fake.jpg');
    final plain = add('b蒜蓉西兰花', cover: 'fake.jpg');
    db.markCooked(cooked.id, 5, null);
    final withChip = db.queryRecipes().firstWhere((r) => r.id == cooked.id);
    final noChip = db.queryRecipes().firstWhere((r) => r.id == plain.id);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 350,
                child: RecipeCard(recipe: withChip, onTap: () {}),
              ),
              SizedBox(
                width: 350,
                child: RecipeCard(recipe: noChip, onTap: () {}),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final h1 = tester.getSize(find.byType(RecipeCard).at(0)).height;
    final h2 = tester.getSize(find.byType(RecipeCard).at(1)).height;
    expect(
      h1,
      h2,
      reason: '原来有没有胶囊差 20dp，两张一样的卡并排就参差',
    );

    // 角标必须落在封面里：封面高 = 卡宽 * 9/16
    final cardTop = tester.getTopLeft(find.byType(RecipeCard).at(0)).dy;
    final coverBottom = cardTop + 350 * 9 / 16;
    final chipTop = tester.getTopLeft(find.text('做过 1 次 · 今天')).dy;
    expect(
      chipTop,
      lessThan(coverBottom),
      reason: '胶囊已经挪到封面上，不该再出现在文字区',
    );
    expect(chipTop, greaterThan(cardTop));
  });

  testWidgets('今日卡没封面时走纸面版：墨字、没有压暗层', (tester) async {
    final r = add('b番茄牛腩汤');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 350,
            child: TodayCard(recipe: r, reason: '还没做过', onOpen: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('今天做'), findsOneWidget, reason: '纸上得说清这是"今天做"');
    expect(find.text('还没做过'), findsOneWidget);

    final name = tester.widget<Text>(find.text('b番茄牛腩汤'));
    expect(
      name.style?.color,
      isNot(const Color(0xFFFFFFFF)),
      reason: '无封面时不能再把字写死成白色：浅底 + 白字 = 一块灰蒙蒙的坏图',
    );
    expect(
      find.byType(Image),
      findsNothing,
      reason: '没有图就不该再去解一张图',
    );
  });

  testWidgets('选菜网格的无图格是虚线框 + 「还没拍照片」', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    add('a可乐鸡翅', cover: 'fake.jpg');
    add('b蒜蓉西兰花');

    await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
    await tester.pumpAndSettle();

    expect(find.byType(DashedPanel), findsWidgets, reason: '空位用虚线，不用实心米块');
    expect(find.text('还没拍照片'), findsWidgets);
    expect(
      find.text('补一张照片'),
      findsNothing,
      reason: '点这格是选中这道菜，不是拍照——不能写成按钮语气',
    );
  });
}
