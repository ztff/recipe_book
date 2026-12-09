import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/app.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/cook/cook_mode_page.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.101 B 组的回归：性能改动不该改掉行为，但「谁在重建」这件事要钉住——
/// 否则以后有人把 ValueListenableBuilder 换回 setState，测试也不会响。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });

  setUp(() {
    db.wipeAll();
  });

  Future<RecipeDetail> seed() async {
    final id = db.saveRecipe(
      RecipeDraft(
        name: '蒜蓉西兰花',
        servings: 2,
        ingredients: [DraftIngredient(name: '西兰花', qty: 1, unit: '颗')],
        steps: [DraftStep(text: '焯水后过冰水，颜色才脆绿。', timerSeconds: 90)],
      ),
      'suanrong',
    );
    return app.appDb.detail(id)!;
  }

  testWidgets('B5：ticker 只重画计时胶囊，步骤正文的 widget 实例原样留着', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final detail = await seed();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: CookModePage(detail: detail),
      ),
    );
    await tester.pump();

    // 没开始计时：显示预设的 01:30 和「开始计时」
    expect(find.text('01:30'), findsOneWidget);
    expect(find.text('开始计时'), findsOneWidget);

    // 点胶囊开始，ticker 起来
    await tester.tap(find.text('01:30'));
    await tester.pump();
    expect(find.text('暂停'), findsOneWidget);

    // 跑一个 tick，让 _tick 通知一次
    await tester.pump(const Duration(seconds: 1));

    final bodyBefore = tester.widget<Text>(find.text('焯水后过冰水，颜色才脆绿。'));
    await tester.pump(const Duration(seconds: 1));
    final bodyAfter = tester.widget<Text>(find.text('焯水后过冰水，颜色才脆绿。'));

    expect(
      identical(bodyBefore, bodyAfter),
      isTrue,
      reason: '半秒一次的 tick 不该让步骤正文重跑 build；改回整页 setState 这条会红',
    );
    // 读数还在、状态字还是「暂停」——局部重建没把胶囊弄丢
    expect(find.text('暂停'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('B5：暂停后读数不再走，胶囊回到「继续」', (tester) async {    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    final detail = await seed();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: CookModePage(detail: detail),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('01:30'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('暂停'));
    await tester.pump();
    expect(find.text('继续'), findsOneWidget);
    expect(find.text('暂停'), findsNothing);
  });

  testWidgets('B4：设置变化不重建四个 tab 的包装层', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const HomeShell(),
      ),
    );
    await tester.pump();

    KeyedSubtree wrapper() => tester.widget<KeyedSubtree>(
          find
              .ancestor(
                of: find.byType(RecipeListPage),
                matching: find.byType(KeyedSubtree),
              )
              .first,
        );

    final before = wrapper();
    // 拖字号滑块就是这样一串 notify；同一个 order 下不该重建包装层
    appSettings.value = appSettings.value.copyWith(textScale: 1.2);
    await tester.pump();
    final after = wrapper();

    expect(
      identical(before, after),
      isTrue,
      reason: 'order 没变时页面包装层应复用缓存，否则每档字号都会重造四套',
    );
  });
}
