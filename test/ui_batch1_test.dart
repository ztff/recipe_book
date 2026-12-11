// 批一 · 五条（U01 / U02 / U03 / U08 / U10）。
//
// U04（详情页「步骤」被浮动底栏切半）没有进这份文件：1.9.121 开 extendBody、
// 1.9.122 压矮胶囊之后，实机滚到底「步骤」标题完整可见 —— 详情页走的是自己
// 的 bottomNavigationBar，从来不走主壳那颗浮起来的胶囊。前提没了，条目移出批一。
//
// 这篇盯的是「用户读不出来的那几处」：
//   U01 今日卡白字压在菜谱正文截图上，逐字重叠（P0）；
//   U02 采购清单勾选框两态两个角（未选中是直角，选中是圆角 2）；
//   U03 识别规则页横滑胶囊 12/6，最后一枚离屏幕右缘只剩 4dp；
//   U08 烹饪模式四行开关，只有「响提示音」没有说明，短一截；
//   U10 备份页那句路径说明上 8 下 12，看着粘在红卡上。
//
// U01 的"这张封面是不是截图裁的"走的是入库判据（`recipes.cover_kind`），
// 像素算法另有测试守着（`screenshot_guess` 那套）。这里直接 `setCoverKind`
// 把结论写进去，只验 UI 三态：截图 → 色卡、真照片 → 铺图白字、没图 → 纸面。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/cook_settings_page.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/features/settings/ingredient_rules_page.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_surfaces.dart';
import 'package:recipe_book/widgets/cover_badge.dart';
import 'package:recipe_book/widgets/dish_glyph.dart';
import 'package:recipe_book/widgets/today_card.dart';

import 'support/test_cover.dart';

void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings();
    appImageDir = Directory.systemTemp.createTempSync('ui_batch1_');
  });

  Widget host(
    Widget child, {
    double textScale = 1.0,
    Brightness brightness = Brightness.dark,
  }) {
    return MaterialApp(
      theme: buildTheme(brightness),
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: c!,
      ),
      home: Scaffold(body: child),
    );
  }

  void phone(WidgetTester tester, {double width = 411, double height = 914}) {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  /// 造一道有封面的菜，返回 RecipeRow。
  RecipeRow addRecipe(String name, String cover) {
    final id = db.saveRecipe(
      RecipeDraft(
        name: name,
        ingredients: [DraftIngredient(name: '盐')],
        steps: [DraftStep(text: '随便做')],
        imagePath: cover,
      ),
      '',
    );
    return db.queryRecipes().firstWhere((r) => r.id == id);
  }

  // -------------------------------------------------------------------------
  // U01：今日卡三种命（1.9.126 起跟"封面三种命"同一条判据）
  // -------------------------------------------------------------------------
  group('U01 今日卡', () {
    /// 把这道菜标成"截图裁的"（等价于启动后 `sweepCoverKinds` 写进去的结论）。
    RecipeRow asShot(RecipeRow r) {
      db.setCoverKind(r.id, true);
      return db.queryRecipes().firstWhere((x) => x.id == r.id);
    }

    testWidgets('判成截图裁的：画菜系色 + 首字，不再铺图', (tester) async {
      phone(tester);
      final r = asShot(addRecipe('回锅肉', writeTestCover('shot.png')));

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('today-card-glyph')),
        findsOneWidget,
        reason: '判成截图就该走色卡，和首页列表卡、选菜网格同一个样子',
      );
      expect(
        find.byType(DishColorCover),
        findsOneWidget,
        reason: '色卡本体必须是那个共用组件，不能在这里另画一套',
      );
      expect(
        find.byType(Image),
        findsNothing,
        reason: '截图压得再淡也是糊字，这张卡上一张图都不该有',
      );

      final name = tester.widget<Text>(find.text('回锅肉'));
      final scheme = Theme.of(tester.element(find.text('回锅肉'))).colorScheme;
      expect(
        name.style!.color,
        scheme.onSurface,
        reason: '色卡底是淡色，墨字压得住；写死白色会飘',
      );
      expect(
        tester.widget<Text>(find.text('还没做过')).style!.color,
        scheme.onSurfaceVariant,
      );
    });

    testWidgets('色卡态不留「拍一张」角标', (tester) async {
      phone(tester);
      final r = asShot(addRecipe('回锅肉', writeTestCover('shot.png')));

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump();

      // 无图那档才该提示"这道菜还差张照片"；有图被判成截图是另一回事，
      // 角标一亮就变成"你压根没拍过"，和事实相反。
      expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);
    });

    testWidgets('真照片还是铺图 + 白字压渐变', (tester) async {
      phone(tester);
      final r = addRecipe('青椒肉丝', writeTestCover('photo.png'));

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '12 天没做了', onOpen: () {})),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('today-card-glyph')), findsNothing);
      expect(find.byType(DishColorCover), findsNothing);
      expect(find.byType(Image), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('青椒肉丝')).style!.color,
        const Color(0xFFFFFFFF),
      );
    });

    testWidgets('没有封面：纸面版 + 「拍一张」角标', (tester) async {
      phone(tester);
      final r = addRecipe('蒸蛋', '');

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('today-card-paper-box')), findsOneWidget);
      expect(find.byType(DishColorCover), findsNothing);
      expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
    });

    testWidgets('同一道菜换了结论，卡面跟着换，不留在上一态', (tester) async {
      phone(tester);
      final r = addRecipe('回锅肉', writeTestCover('flip.png'));

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);

      // 体检页刚把这张判成截图 → 同一个 RecipeRow 换成带 coverKind 的。
      await tester.pumpWidget(
        host(
          TodayCard(recipe: asShot(r), reason: '还没做过', onOpen: () {}),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('today-card-glyph')),
        findsOneWidget,
        reason: '结论变了卡面不跟着变，就是状态还粘在上一张上',
      );
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('色卡态「换一个」还在，且不带黑底', (tester) async {
      phone(tester);
      final r = asShot(addRecipe('回锅肉', writeTestCover('shot.png')));

      await tester.pumpWidget(
        host(
          TodayCard(
            recipe: r,
            reason: '还没做过',
            onOpen: () {},
            onShuffle: () {},
          ),
        ),
      );
      await tester.pump();

      final box = tester.widget<Container>(
        find.byKey(const ValueKey('today-card-shuffle')),
      );
      expect((box.decoration! as BoxDecoration).color, isNull,
          reason: '62% 黑底是给照片准备的，压在淡色卡上就是一块脏灰');
      expect(find.text('换一个'), findsOneWidget);
    });

    testWidgets('135% 字号下色卡态不溢出', (tester) async {
      phone(tester);
      final r = asShot(addRecipe('番茄牛腩汤', writeTestCover('shot.png')));

      await tester.pumpWidget(
        host(
          TodayCard(
            recipe: r,
            reason: '18 天没做了 · 上次用了 45 分钟',
            onOpen: () {},
            onShuffle: () {},
          ),
          textScale: 1.35,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  // -------------------------------------------------------------------------
  // U02：勾选框两态同一个角
  // -------------------------------------------------------------------------
  testWidgets('U02 勾选框勾前勾后都是圆角 4', (tester) async {
    phone(tester);
    final id = db.saveRecipe(
      RecipeDraft(
        name: '红烧排骨',
        ingredients: [DraftIngredient(name: '猪肋排', qty: 500, unit: '克')],
        steps: [DraftStep(text: '焯水')],
      ),
      'hspaigu',
    );
    db.replaceShopping(
      [(name: '猪肋排', qty: 500, unit: '克', group: 0)],
      dishes: [(recipeId: id, name: '红烧排骨', servings: 2)],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const ShoppingPage(),
      ),
    );
    await tester.pumpAndSettle();

    final box = tester.widget<M3ECheckbox>(find.byType(M3ECheckbox));
    final unchecked =
        (box.uncheckedChild! as DecoratedBox).decoration as BoxDecoration;
    expect(unchecked.borderRadius, BorderRadius.circular(4));
    expect((unchecked.border! as Border).top.width, 2);

    final checked =
        (box.checkedChild! as DecoratedBox).decoration as BoxDecoration;
    expect(
      checked.borderRadius,
      BorderRadius.circular(4),
      reason: '勾上那一下也得是 4，不然还是两个角',
    );
  });

  // -------------------------------------------------------------------------
  // U03：识别规则页横滑胶囊边距
  // -------------------------------------------------------------------------
  testWidgets('U03 识别规则页胶囊行是 20 / 8，不是 12 / 6', (tester) async {
    phone(tester, width: 1080, height: 2400);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const IngredientRulesPage(),
      ),
    );
    await tester.pumpAndSettle();

    final row = tester.widget<ListView>(
      find.byWidgetPredicate(
        (w) => w is ListView && w.scrollDirection == Axis.horizontal,
      ),
    );
    expect(row.padding, const EdgeInsets.symmetric(horizontal: 20));

    final firstPad = tester.widget<Padding>(
      find
          .descendant(
            of: find.byWidgetPredicate(
              (w) => w is ListView && w.scrollDirection == Axis.horizontal,
            ),
            matching: find.byType(Padding),
          )
          .first,
    );
    expect(firstPad.padding, const EdgeInsets.only(right: 8));
  });

  // -------------------------------------------------------------------------
  // U08：烹饪模式四行都有说明
  // -------------------------------------------------------------------------
  testWidgets('U08 四行开关都带说明，响提示音不再短一截', (tester) async {
    phone(tester, width: 1080, height: 2400);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const CookSettingsPage(),
      ),
    );
    await tester.pumpAndSettle();

    for (final line in ['做菜时不让屏幕自动熄灭', '跟系统闹钟音量', '手机端生效', '切到后台或锁屏也能提醒']) {
      expect(find.text(line), findsOneWidget, reason: '缺了这句：' + line);
    }
  });

  // -------------------------------------------------------------------------
  // U10：备份页说明行离红卡远一点
  // -------------------------------------------------------------------------
  testWidgets('U10 备份页说明行上 16 下 12', (tester) async {
    phone(tester, width: 1080, height: 2400);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const DataSettingsPage(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final note = tester
        .widgetList<AppNote>(find.byType(AppNote))
        .firstWhere((n) => n.text.contains('recipe_book_backup'));
    expect(note.padding, const EdgeInsets.only(left: 4, top: 16));

    // 下面那颗 SizedBox(12) 还在，两头才不至于一头松一头紧。
    expect(find.byType(DataSettingsPage), findsOneWidget);
    expect(
      note.padding.resolve(TextDirection.ltr).top,
      greaterThan(12),
      reason: '上边距得比下边距大，否则又粘回红卡上',
    );
  });
  // -------------------------------------------------------------------------
  // U01b：「换一个」压在照片上的底色
  // -------------------------------------------------------------------------
  testWidgets('「换一个」压在图上时底色 62%，浅色主题下也不发灰', (tester) async {
    phone(tester);
    final r = addRecipe('回锅肉', writeTestCover('chip.png'));

    for (final b in [Brightness.dark, Brightness.light]) {
      await tester.pumpWidget(
        host(
          TodayCard(recipe: r, reason: '还没做过', onOpen: () {}, onShuffle: () {}),
          brightness: b,
        ),
      );
      await tester.pump();

      final box = tester.widget<Container>(
        find.byKey(const ValueKey('today-card-shuffle')),
      );
      final color = (box.decoration! as BoxDecoration).color!;

      // 底色不跟主题走 —— 它压的是照片，照片不会因为换主题变亮。
      // 30% 那档压纯白只到 #B3B3B3，白字浮在浅灰上；62% 落到 #666。
      expect(color.a, closeTo(0x9E / 255, 1e-6), reason: '$b 下底色该是 62%，不是随主题变');
      expect(
        color.computeLuminance(),
        lessThan(0.10),
        reason: '$b 下底得够暗，白字才站得住',
      );

      // 白字本身没动。
      final label = tester.widget<Text>(find.text('换一个'));
      expect(label.style!.color!.computeLuminance(), greaterThan(0.85));
    }
  });
  // -------------------------------------------------------------------------
  // 1.9.123 尾巴：「今天做」不再压封面 / 设置页写生效字号
  // -------------------------------------------------------------------------
  testWidgets('有图的今日卡：封面左上不留角标，「今天做」在文字区', (tester) async {
    phone(tester);
    final r = addRecipe('回锅肉', writeTestCover('badge.png'));

    await tester.pumpWidget(
      host(
        TodayCard(recipe: r, reason: '还没做过', onOpen: () {}, onShuffle: () {}),
      ),
    );
    await tester.pump();

    expect(
      find.byType(CoverBadge),
      findsNothing,
      reason: '角标压在封面自带的大标题上，盖掉头一个字',
    );
    expect(find.text('今天做'), findsOneWidget, reason: '词不能丢，只是换了位置');

    // 位置：在菜名上方，和菜名同一块文字区。
    final label = tester.getRect(find.text('今天做'));
    final name = tester.getRect(find.text('回锅肉'));
    expect(label.bottom, lessThanOrEqualTo(name.top));
  });

  testWidgets('设置页副标题写生效字号，不写滑块值', (tester) async {
    phone(tester);
    // App 设 130%，系统 135% —— 实际渲染取较大的那个。
    appSettings.value = const AppSettings(textScale: 1.3);

    await tester.pumpWidget(host(const SettingsPage(), textScale: 1.35));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.textContaining('字号 135%'),
      findsOneWidget,
      reason: '这行写 130%、整页按 135% 排，和外观页对不上',
    );
    expect(find.textContaining('字号 130%'), findsNothing);
  });
}
