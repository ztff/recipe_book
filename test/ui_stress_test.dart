import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/features/stats/stats_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 窄屏（320dp）+ 135% 字号的挤压扫描：把每个根页都摆一遍，抓 RenderFlex
/// 溢出。release 包里溢出表现为截断或黄黑条，平时看不出来，只有这种组合才暴露。
void main() {
  late AppDb db;
  late int recipeId;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() {
    db.wipeAll();
    recipeId = db.saveRecipe(
      RecipeDraft(
        name: '红烧排骨',
        servings: 2,
        tags: const ['硬菜', '招待'],
        ingredients: [
          DraftIngredient(name: '猪肋排', qty: 500, unit: '克'),
          DraftIngredient(name: '生抽', qty: 3, unit: '汤匙', grp: '调料'),
        ],
        steps: [DraftStep(text: '焯水，撇干净浮沫。', timerSeconds: 300)],
      ),
      'hongshaopaigu',
    );
  });

  Future<void> pumpNarrow(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.35)),
          child: child!,
        ),
        home: child,
      ),
    );
    await tester.pumpAndSettle();
  }

  final pages = <String, Widget Function()>{
    '首页': () => const RecipeListPage(),
    '选菜': () => const PickTabPage(),
    '统计': () => const StatsPage(),
    '设置': () => const SettingsPage(),
    '详情': () => RecipeDetailPage(recipeId: recipeId),
    '清单': () => const ShoppingPage(),
  };

  for (final e in pages.entries) {
    testWidgets('窄屏大字号：${e.key}不溢出', (tester) async {
      await pumpNarrow(tester, e.value());
      expect(tester.takeException(), isNull);
    });
  }
}
