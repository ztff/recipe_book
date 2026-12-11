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
// U01 的纸带判定（`coverNeedsPlate`）走的是 `guessCoverPatchOfFile` 的真判据，
// 它的像素算法另有截图判据的测试守着（`screenshot_guess` 那套）。这里用
// `debugCoverPlateJudge` 直接把"判成什么"喂进去，只验 UI 通路：判中了长什么
// 样、判不中退回什么、判错了会不会白垫一条带。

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
    debugClearCoverPlateMemo();
    appImageDir = Directory.systemTemp.createTempSync('ui_batch1_');
  });
  tearDownAll(() {
    debugCoverPlateJudge = null;
    debugClearCoverPlateMemo();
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
  // U01：今日卡纸带
  // -------------------------------------------------------------------------
  group('U01 今日卡', () {
    testWidgets('封面判成浅底截图时垫纸带，字从白改墨', (tester) async {
      phone(tester);
      debugCoverPlateJudge = (_) async => true;
      final r = addRecipe('回锅肉', writeTestCover('shot.png'));

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump(); // 判定是异步的，走完这一帧才切到纸带

      expect(
        find.byKey(const ValueKey('today-card-plate')),
        findsOneWidget,
        reason: '判成浅底就该有纸带，否则白字还是压在黑字上',
      );

      final name = tester.widget<Text>(find.text('回锅肉'));
      final scheme = Theme.of(tester.element(find.text('回锅肉'))).colorScheme;
      expect(
        name.style!.color,
        scheme.onSurface,
        reason: '纸带上是墨字；还是白色就说明改了底没改字，压不住',
      );

      final reasonText = tester.widget<Text>(find.text('还没做过'));
      expect(reasonText.style!.color, scheme.onSurfaceVariant);
    });

    testWidgets('真照片不垫纸带，还是白字压渐变', (tester) async {
      phone(tester);
      debugCoverPlateJudge = (_) async => false;
      final r = addRecipe('青椒肉丝', writeTestCover('photo.png'));

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '12 天没做了', onOpen: () {})),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('today-card-plate')), findsNothing);
      expect(find.byKey(const ValueKey('today-card-plate-fade')), findsNothing);
      final name = tester.widget<Text>(find.text('青椒肉丝'));
      expect(name.style!.color, const Color(0xFFFFFFFF));
    });

    testWidgets('判定抛错时退回渐变，不白垫一条纸带', (tester) async {
      phone(tester);
      debugCoverPlateJudge = (_) async => throw StateError('文件读不了');
      final r = addRecipe('蒸蛋', writeTestCover('broken.png'));

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('today-card-plate')), findsNothing);
      expect(
        tester.widget<Text>(find.text('蒸蛋')).style!.color,
        const Color(0xFFFFFFFF),
      );
    });

    // ⚠️ 规格变更（1.9.125 · U01 · 纸带实体化）
    // 原来断言 0.97 半透 + 28dp 渐隐。1.9.125 把纸带改成不透明、渐隐加到 48dp：
    // 0.97 在"正文截图"类封面下会把底下成段的黑字透出来（3% 在深色底上足够读整行），
    // 残字浮在纸带上就是"看着脏"；28dp 只吃掉 3/4 行，剩半行残字和「今天做」黏在一起。
    testWidgets('纸带不透明，上沿 48dp 渐隐到透明', (tester) async {
      phone(tester);
      debugCoverPlateJudge = (_) async => true;
      final r = addRecipe('回锅肉', writeTestCover('shot2.png'));

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump();

      final plate = tester.widget<Container>(
        find.byKey(const ValueKey('today-card-plate')),
      );
      final color = plate.color!;
      expect(color.a, 1.0, reason: '1.9.125：纸带是实心纸，不透底下正文');

      final fade = tester.widget<Container>(
        find.byKey(const ValueKey('today-card-plate-fade')),
      );
      expect(fade.constraints?.maxHeight, 48);
      final gradient =
          (fade.decoration! as BoxDecoration).gradient! as LinearGradient;
      expect(gradient.colors.first.a, 0, reason: '上沿必须全透，否则是一道硬边');
      expect(gradient.colors.last.a, 1.0);
    });

    // 1.9.125：纸色蒙版只叠给"正文截图"类封面，照片一个像素不动。
    //
    // 深浅两档分成两条测，不放在同一条里换 brightness 重建——
    // MaterialApp 换 theme 走的是 AnimatedTheme（默认 200ms 过渡），
    // pump 一帧拿到的还是旧主题算出来的 alpha，断言会读到 0.45。
    testWidgets('纸色蒙版：浅色 0.38', (tester) async {
      phone(tester);
      debugCoverPlateJudge = (_) async => true;
      final r = addRecipe('回锅肉', writeTestCover('veil-light.png'));

      await tester.pumpWidget(
        host(
          TodayCard(recipe: r, reason: '还没做过', onOpen: () {}),
          brightness: Brightness.light,
        ),
      );
      await tester.pump();
      final veil = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('today-card-veil')),
      );
      expect(
        (veil.decoration as BoxDecoration).color!.a,
        closeTo(0.38, 0.005),
        reason: '浅色 surface 压白底截图：读不成句，但也不能压到跟纸带抢对比',
      );
    });

    testWidgets('纸色蒙版：深色 0.62', (tester) async {
      phone(tester);
      debugCoverPlateJudge = (_) async => true;
      final r = addRecipe('回锅肉', writeTestCover('veil-dark.png'));

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump();
      final veil = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('today-card-veil')),
      );
      expect(
        (veil.decoration as BoxDecoration).color!.a,
        closeTo(0.62, 0.005),
        reason: '深色是把白底压暗，0.48 只有一块浅灰板，0.62 才读不出字',
      );
    });

    testWidgets('纸色蒙版不加给照片封面', (tester) async {
      phone(tester);
      debugCoverPlateJudge = (_) async => false;
      final r = addRecipe('白灼虾', writeTestCover('photo.png'));

      await tester.pumpWidget(
        host(TodayCard(recipe: r, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('today-card-veil')), findsNothing);
      expect(find.byKey(const ValueKey('today-card-plate')), findsNothing);
    });

    testWidgets('换一道菜会重判，不把上一张的结论留在新卡上', (tester) async {
      phone(tester);
      debugCoverPlateJudge = (file) async => file.path.contains('plate.png');
      final a = addRecipe('回锅肉', writeTestCover('plate.png'));
      final b = addRecipe('青椒肉丝', writeTestCover('plain.png'));

      await tester.pumpWidget(
        host(TodayCard(recipe: a, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('today-card-plate')), findsOneWidget);

      await tester.pumpWidget(
        host(TodayCard(recipe: b, reason: '还没做过', onOpen: () {})),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('today-card-plate')),
        findsNothing,
        reason: '第二张是照片，不能继承第一张的纸带',
      );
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
    debugCoverPlateJudge = (_) async => false; // 走图上分支，不垫纸带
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
    debugCoverPlateJudge = (_) async => false; // 走照片分支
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
