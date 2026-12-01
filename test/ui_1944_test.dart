import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/app_surfaces.dart';
import 'package:recipe_book/widgets/recipe_card.dart';

/// 1.9.44：没封面的菜从「96dp 白卡 + 米色占位块」改成纸面上的清单行。
///
/// 原来的做法是同一条列表里 300dp 大图卡和 96dp 细卡交替，体量差 3 倍而卡片
/// 间距只有 12dp——一屏要在大图和细条之间来回切，看着像排版坏了
/// （docs/ui-list-rhythm-1.9.md）。现在有图的走图册、没图的走目录。
void main() {
  AppDb? db;

  void seed({required List<String> withCover, required List<String> noCover}) {
    db = AppDb.memory();
    app.appDb = db!;
    addTearDown(() => db!.close());
    addTearDown(() => appSettings.value = const AppSettings());
    appSettings.value = const AppSettings(defaultSort: 'name');
    appImageDir = Directory.systemTemp.createTempSync('ui1944_');
    void add(String name, String? cover) {
      db!.saveRecipe(
        RecipeDraft(
          name: name,
          ingredients: [DraftIngredient(name: '盐')],
          steps: [DraftStep(text: '随便做')],
          // 1.9.46 起「有没有封面」要真去看文件，所以这里真写一张图
          imagePath: cover == null ? null : writeTestCover(cover),
        ),
        '',
      );
    }

    for (final n in withCover) {
      add(n, 'fake_cover.jpg');
    }
    for (final n in noCover) {
      add(n, null);
    }
  }

  Future<void> openPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: RecipeListPage()));
    await tester.pumpAndSettle();
  }

  testWidgets('没封面的菜走清单行，不再撑白卡', (tester) async {
    // 今日卡会拿走一道，所以每类都给两道，保证列表里两种都还在
    seed(
      withCover: ['a拌面', 'a牛腩'],
      noCover: ['b西兰花', 'b豆腐', 'b鸡翅', 'b排骨'],
    );
    await openPage(tester);

    expect(find.byType(RecipeCard), findsWidgets, reason: '有封面仍是 16:9 大图卡');
    expect(
      find.byType(RecipeCompactTile),
      findsNothing,
      reason: '浏览态不该再出现 96dp 白卡——那是搜索态的版式',
    );

    // 无图的菜排在两张图卡后面，往下滚到它们
    for (var i = 0; i < 3; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
    }
    expect(find.byType(RecipeListRow), findsWidgets, reason: '没封面的改成清单行');
    expect(
      find.descendant(
        of: find.byType(RecipeListRow),
        matching: find.text('b鸡翅'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('全是没封面的菜时，一张大图卡都不画', (tester) async {
    seed(withCover: [], noCover: ['b西兰花', 'b豆腐', 'b鸡翅', 'b排骨']);
    await openPage(tester);

    expect(
      find.byType(RecipeCard),
      findsNothing,
      reason: '没有一张真照片时全是清单行，整页不会出现孤零零的大图卡',
    );
    expect(find.byType(RecipeListRow), findsWidgets);
  });

  testWidgets('清单行是一行纸面：约 65dp 高、不套卡、组内才画发丝线', (tester) async {
    seed(withCover: [], noCover: ['b西兰花']);
    final r = db!.queryRecipes().first;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 350,
                child: RecipeListRow(
                  recipe: r,
                  onTap: () {},
                  showDivider: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final h = tester.getSize(find.byType(RecipeListRow)).height;
    expect(h, inInclusiveRange(60, 72), reason: '压到 ~65dp：一行一个人一眼扫完');
    expect(
      find.byType(AppCard),
      findsNothing,
      reason: '清单行不套白卡——套了就跟大图卡又是同一种"盒子"',
    );

    int hairlines() => tester
        .widgetList<Container>(find.byType(Container))
        .where((c) => c.constraints?.maxHeight == 1)
        .length;
    expect(hairlines(), 1, reason: '组内用一条 1px 线分隔');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 350,
                child: RecipeListRow(
                  recipe: r,
                  onTap: () {},
                  showDivider: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(hairlines(), 0, reason: '组尾不画线，否则线会孤零零浮在空白上');
  });

  testWidgets('清单行也带「做过 N 次」胶囊', (tester) async {
    seed(withCover: [], noCover: ['b西兰花']);
    db!.markCooked(db!.queryRecipes().first.id, 4, null);
    final r = db!.queryRecipes().first;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 350,
            child: RecipeListRow(recipe: r, onTap: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('做过 1 次 · 今天'),
      findsOneWidget,
      reason: '旧细行把这颗胶囊丢了，同一道菜换个版式就少一条信息',
    );
  });
}
