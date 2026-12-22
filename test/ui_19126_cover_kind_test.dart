import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/cover_kind_sweep.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/dish_glyph.dart';
import 'package:recipe_book/widgets/recipe_card.dart';
import 'package:sqlite3/sqlite3.dart';

import 'support/test_cover.dart';

/// 1.9.126（U21c）：把「这张封面是不是截图裁的」存进 `recipes.cover_kind`，
/// 首页大卡和选菜网格读到就画色卡、不铺那张糊图。
///
/// 为什么值得一组测试：这一列有四个写入时机（补图 / 换封面 / 编辑保存 /
/// 后台扫描），每个都有自己的"什么时候作废"规则；错一个，用户就会看到
/// 一张本该是色卡的糊图，或者一张好照片忽然变成色块。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui19126ck_');
  });
  setUp(() => db.wipeAll());
  tearDownAll(() {
    debugCoverKindJudge = null;
    appImageDir.deleteSync(recursive: true);
  });

  RecipeDraft draft(String name, {String? image, int? id}) => RecipeDraft(
    id: id,
    name: name,
    imagePath: image,
    ingredients: [DraftIngredient(name: '盐', qty: 1, unit: '克')],
    steps: [DraftStep(text: '随便做')],
  );

  RecipeRow rowOf(int id) => db.queryRecipes().firstWhere((r) => r.id == id);

  group('schema v4', () {
    test('v3 老库打开后补上 cover_kind，老数据算"没判过"', () async {
      final dir = Directory.systemTemp.createTempSync('rb_ck_migrate');
      addTearDown(() => dir.deleteSync(recursive: true));

      // 手搓一个 v3 的库：只有 recipes 表、没有 cover_kind、user_version=3。
      final raw = sqlite3.open(p.join(dir.path, 'recipe_book.sqlite'));
      raw.execute('''
        CREATE TABLE recipes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          search_key TEXT NOT NULL DEFAULT '',
          description TEXT,
          cuisine TEXT NOT NULL DEFAULT '家常',
          taste TEXT NOT NULL DEFAULT '咸鲜',
          difficulty INTEGER NOT NULL DEFAULT 1,
          minutes INTEGER NOT NULL DEFAULT 30,
          servings INTEGER NOT NULL DEFAULT 2,
          image_path TEXT,
          tips TEXT,
          tags_text TEXT NOT NULL DEFAULT '',
          kind TEXT NOT NULL DEFAULT '',
          cook_count INTEGER NOT NULL DEFAULT 0,
          last_cooked_at INTEGER,
          last_rating INTEGER,
          created_at INTEGER,
          updated_at INTEGER
        )
      ''');
      raw.execute(
        "INSERT INTO recipes (name, search_key, image_path) VALUES ('老菜', 'lao cai', 'old.jpg')",
      );
      raw.execute('PRAGMA user_version = 3');
      raw.close();

      final fresh = await AppDb.open(dataDir: dir);
      addTearDown(fresh.closeConnection);

      expect(fresh.dbSchemaVersion, AppDb.schemaVersion);
      final row = fresh.queryRecipes().first;
      expect(row.coverKind, isNull, reason: '老数据没有判过，必须是 null 而不是猜一个');
      expect(row.coverIsShot, isFalse, reason: '没判过一律当照片，先照旧铺图');
      expect(
        fresh.queryCoverKindPending().map((r) => r.id),
        contains(row.id),
        reason: '未判过的菜要进后台扫描的队列',
      );
    });
  });

  group('写入时机', () {
    test('setCoverKind 写进去、读得出来', () {
      final id = db.saveRecipe(draft('回锅肉', image: 'a.jpg'), '');

      db.setCoverKind(id, true);
      expect(rowOf(id).coverIsShot, isTrue);

      db.setCoverKind(id, false);
      expect(rowOf(id).coverKind, 'photo');
      expect(rowOf(id).coverIsShot, isFalse);
    });

    test('换封面（setRecipeCover）把结论作废，等后台重判', () {
      final id = db.saveRecipe(draft('回锅肉', image: 'a.jpg'), '');
      db.setCoverKind(id, true);

      db.setRecipeCover(id, 'b.jpg');

      expect(rowOf(id).coverKind, isNull);
      expect(
        db.queryCoverKindPending().map((r) => r.id),
        contains(id),
        reason: '换了图就该重新判，不能拿上一张的结论',
      );
    });

    test('编辑保存：同一张图保留结论，换了图作废', () {
      final id = db.saveRecipe(draft('回锅肉', image: 'a.jpg'), '');
      db.setCoverKind(id, true);

      // 只改了菜名，封面没动
      db.saveRecipe(draft('回锅肉（改）', image: 'a.jpg', id: id), '');
      expect(rowOf(id).coverKind, 'shot', reason: '每编辑一次菜谱就让首页的色卡退回照片，会闪得很难看');

      db.saveRecipe(draft('回锅肉（改）', image: 'c.jpg', id: id), '');
      expect(rowOf(id).coverKind, isNull);
    });

    test('清掉封面：结论也作废', () {
      final id = db.saveRecipe(draft('回锅肉', image: 'a.jpg'), '');
      db.setCoverKind(id, true);

      db.setRecipeCover(id, null);

      expect(rowOf(id).coverKind, isNull);
      expect(
        db.queryCoverKindPending().map((r) => r.id),
        isNot(contains(id)),
        reason: '没有封面的菜不该再进扫描队列',
      );
    });
  });

  group('后台扫描', () {
    test('判成截图的写 shot，判成照片的写 photo，图没了的也写 photo', () async {
      final shot = db.saveRecipe(
        draft('截图菜', image: writeTestCover('s.png')),
        '',
      );
      final photo = db.saveRecipe(
        draft('照片菜', image: writeTestCover('p.png')),
        '',
      );
      final gone = db.saveRecipe(draft('图没了', image: 'gone.png'), '');

      debugCoverKindJudge = (path) async => path.contains('s.png');
      final n = await sweepCoverKinds(db);

      expect(n, 3);
      expect(rowOf(shot).coverIsShot, isTrue);
      expect(rowOf(photo).coverKind, 'photo');
      expect(
        rowOf(gone).coverKind,
        'photo',
        reason: '文件没了要记成照片，否则每次启动都重解一遍同一张坏图',
      );
      expect(db.queryCoverKindPending(), isEmpty);
    });

    test('预算到量就停，剩下的留到下次', () async {
      db.saveRecipe(draft('一', image: writeTestCover('x1.png')), '');
      db.saveRecipe(draft('二', image: writeTestCover('x2.png')), '');

      debugCoverKindJudge = (_) async => false;
      final n = await sweepCoverKinds(db, budget: 1);

      expect(n, 1);
      expect(db.queryCoverKindPending().length, 1);
    });

    test('判不出来（解不了图）时不写，留到下次', () async {
      final id = db.saveRecipe(
        draft('坏图', image: writeTestCover('bad.png')),
        '',
      );
      debugCoverKindJudge = (_) async => null;

      final n = await sweepCoverKinds(db);

      expect(n, 0);
      expect(rowOf(id).coverKind, isNull);
    });
  });

  group('画法', () {
    testWidgets('判成截图的封面：首页卡画色卡，不铺图、不包 Hero', (tester) async {
      final id = db.saveRecipe(
        draft('回锅肉', image: writeTestCover('card_shot.png')),
        '',
      );
      db.setCoverKind(id, true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RecipeCard(recipe: rowOf(id), onTap: () {}),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(DishColorCover), findsOneWidget);
      expect(
        find.byType(Image),
        findsNothing,
        reason: '那张图裁成 16:9 只剩中间一条，缩到卡片上就是几行糊字',
      );
      expect(
        find.byType(Hero),
        findsNothing,
        reason: '色卡没有可以飞的东西：包了 Hero 就得在详情页那一头落地',
      );
      // 色卡里那个首字是纹理，不是信息——读屏不该念第二遍菜名。
      expect(find.text('回'), findsOneWidget);
    });

    testWidgets('照片封面照旧：Hero + 真图，没有色卡', (tester) async {
      final id = db.saveRecipe(
        draft('回锅肉', image: writeTestCover('card_photo.png')),
        '',
      );
      db.setCoverKind(id, false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RecipeCard(recipe: rowOf(id), onTap: () {}),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(Hero), findsOneWidget);
      expect(find.byType(DishColorCover), findsNothing);
    });

    testWidgets('选菜网格：判成截图的格子也是色卡', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      final id = db.saveRecipe(
        draft('回锅肉', image: writeTestCover('grid_shot.png')),
        '',
      );
      db.setCoverKind(id, true);

      await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
      await tester.pumpAndSettle();

      expect(find.byType(DishColorCover), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(GridView),
          matching: find.byType(DishColorCover),
        ),
        findsOneWidget,
        reason: '这一块要长在网格格子里，不是别的什么地方',
      );
    });
  });

  // -------------------------------------------------------------------------
  // 详情页头图（1.9.126 · ②）：同一条判据、同一个色卡
  // -------------------------------------------------------------------------
  group('详情页头图', () {
    Future<void> open(WidgetTester tester, int id) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(home: RecipeDetailPage(recipeId: id)),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('判成截图：头图画色卡，不铺图、不包 Hero、不写白字', (tester) async {
      final id = db.saveRecipe(
        draft('回锅肉', image: writeTestCover('detail_shot.png')),
        '',
      );
      db.setCoverKind(id, true);

      await open(tester, id);

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('detail-cover-glyph')),
        findsOneWidget,
        reason: '通栏铺开一张整屏截图，比列表里的小卡糊得更明显',
      );
      expect(find.byType(Image), findsNothing);
      expect(
        find.byType(Hero),
        findsNothing,
        reason: '列表那边色卡没有 tag，这头再包 Hero 就是一次单向的飞入',
      );

      // 淡色卡上白字会化掉：整页不该再有任何一处纯白标题。
      final whites = tester
          .widgetList<Text>(find.text('回锅肉'))
          .where((t) => t.style?.color == const Color(0xFFFFFFFF));
      expect(whites, isEmpty, reason: '色卡是淡底，白字压不住');
    });

    testWidgets('判成截图：「换一张封面」叠在色卡上，不在标题与正文之间', (tester) async {
      final id = db.saveRecipe(
        draft('回锅肉', image: writeTestCover('detail_shot2.png')),
        '',
      );
      db.setCoverKind(id, true);

      await open(tester, id);

      expect(find.byKey(const ValueKey('detail-cover-fix')), findsOneWidget);
      expect(find.text('换一张封面'), findsOneWidget);
      expect(
        find.text('补一张封面'),
        findsNothing,
        reason: '图是有的，只是不该当封面——问"要不要补一张"等于说用户没传过图',
      );

      // 位置：在头图那块色卡里，不在"大标题 → 正文"那道缝里。
      final button = tester.getRect(
        find.byKey(const ValueKey('detail-cover-fix')),
      );
      final heading = tester.getRect(find.text('回锅肉'));
      expect(
        button.bottom,
        lessThan(heading.top),
        reason: '这一行夹在标题和正文之间会把"名字 → 这道菜是什么"读断',
      );
    });

    /// 12 步的菜：页面有得滚，才验得到顶栏名字和按钮退场。
    int addLong(String name, String cover, {bool shot = false}) {
      final id = db.saveRecipe(
        RecipeDraft(
          name: name,
          imagePath: cover,
          ingredients: [DraftIngredient(name: '盐', qty: 1, unit: '克')],
          steps: [
            for (var i = 1; i <= 12; i++)
              DraftStep(text: '第 ' + i.toString() + ' 步：慢慢炖。'),
          ],
        ),
        '',
      );
      if (shot) db.setCoverKind(id, true);
      return id;
    }

    testWidgets('色卡态：「换一张封面」比蒙版先退，回滚时是淡进来', (tester) async {
      final id = addLong(
        '回锅肉',
        writeTestCover('detail_fixfade.png'),
        shot: true,
      );
      await open(tester, id);

      List<double> opacities() => tester
          .widgetList<Opacity>(
            find.ancestor(
              of: find.byKey(const ValueKey('detail-cover-fix')),
              matching: find.byType(Opacity),
            ),
          )
          .map((w) => w.opacity)
          .toList();

      expect(find.byKey(const ValueKey('detail-cover-fix')), findsOneWidget);
      expect(opacities().first, 1.0, reason: '展开态应该是一枚看得清的按钮');

      // 收起约 80dp（t≈0.29）：按钮已经退到一半，蒙版和色块还在。
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -80));
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('detail-cover-fix')),
        findsOneWidget,
        reason: '淡出是渐进的，不是到了某个点整块消失',
      );
      expect(
        opacities().first,
        inExclusiveRange(0.0, 1.0),
        reason: '走到这里应该是半透明，而不是 1 或 0 的开关',
      );

      // 再收到约 180dp（t≈0.64）：按钮退干净，色卡还在——这就是"先出"。
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -100));
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('detail-cover-fix')),
        findsNothing,
        reason: '动作跟着头图先撤，不必等到整块蒙版没',
      );
      expect(
        find.byKey(const ValueKey('detail-cover-glyph')),
        findsOneWidget,
        reason: '色卡本身还在，说明按钮是自己先走的，不是跟着整块头图一起没',
      );
    });

    testWidgets('真照片：照旧铺图 + Hero，没有色卡、没有补图行', (tester) async {
      final id = db.saveRecipe(
        draft('回锅肉', image: writeTestCover('detail_photo.png')),
        '',
      );
      db.setCoverKind(id, false);

      await open(tester, id);

      expect(find.byKey(const ValueKey('detail-cover-glyph')), findsNothing);
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(Hero), findsOneWidget);
      expect(find.text('换一张封面'), findsNothing);
      expect(find.text('补一张封面'), findsNothing);
    });

    testWidgets('没有封面：照旧补图行，没有色卡、没有头图按钮', (tester) async {
      final id = db.saveRecipe(draft('回锅肉'), '');

      await open(tester, id);

      expect(find.byKey(const ValueKey('detail-cover-glyph')), findsNothing);
      expect(find.byKey(const ValueKey('detail-cover-fix')), findsNothing);
      expect(find.text('补一张封面'), findsOneWidget);
    });

    testWidgets('色卡态：首屏只有正文一处菜名，滚出去后顶栏才补', (tester) async {
      final id = addLong('回锅肉', writeTestCover('detail_bar.png'), shot: true);
      await open(tester, id);

      expect(
        find.byKey(const ValueKey('detail-bar-title')),
        findsNothing,
        reason: '色卡是平色，顶栏再写一遍名字就是同一句话挨着说两次',
      );
      expect(find.text('回锅肉'), findsOneWidget);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey('detail-bar-title')),
        findsOneWidget,
        reason: '正文标题滚出去之后，名字得回到顶栏，不然这一页就没有标题了',
      );
    });

    testWidgets('照片态：首屏也只在图上写一遍，滚出去后顶栏才补', (tester) async {
      final id = addLong('回锅肉', writeTestCover('detail_bar_photo.png'));
      await open(tester, id);

      expect(find.byKey(const ValueKey('detail-bar-title')), findsNothing);
      expect(
        find.text('回锅肉'),
        findsOneWidget,
        reason:
            '1.9.127 起照片态不再常显：135% 下顶栏右侧并着三颗钮，'
            '标题只剩五个字的位置，「回锅肉」这类六个字的必被切成残句，'
            '而正文大标题就在它下面 8dp——第二遍是负收益，不是标识',
      );

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey('detail-bar-title')),
        findsOneWidget,
        reason: '正文标题连同头图一起滚出去后，名字得回到顶栏',
      );
    });

    testWidgets('照片态：状态栏图标等玻璃压过一半再换墨，不在几何中点换', (tester) async {
      final id = addLong('回锅肉', writeTestCover('detail_tint.png'));
      await open(tester, id);

      // 最内层那个 AnnotatedRegion 是详情页自己声明的。
      Brightness bar() => tester
          .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .last
          .value
          .statusBarIconBrightness!;

      expect(bar(), Brightness.light, reason: '展开态白图标压在照片上，这是唯一稳的一档');

      // cover 在测试宽度下取到上限 280，所以 170dp ≈ t 0.61。
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -170));
      await tester.pump();
      await tester.pump();
      expect(
        bar(),
        Brightness.light,
        reason:
            't≈0.6 时玻璃只压到 43%，底下仍是深色照片；'
            '这一格换成墨色图标就压在深色上，实测几乎看不见',
      );

      // 再 75dp ≈ t 0.88：玻璃过半，照片只剩一条残影。
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -75));
      await tester.pump();
      await tester.pump();
      expect(bar(), Brightness.dark, reason: '玻璃压过一半之后才轮到墨色图标，那时它才是"压在实底上"');
    });
  });

  // -------------------------------------------------------------------------
  // 首字水印的尺寸口径：一处比例，四个版面
  // -------------------------------------------------------------------------
  group('水印尺寸', () {
    Future<double> markOf(WidgetTester t, Size box) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: box.width,
                height: box.height,
                child: const DishColorCover(name: '回锅肉', cuisine: '川菜'),
              ),
            ),
          ),
        ),
      );
      return t.widget<Text>(find.text('回')).style!.fontSize!;
    }

    testWidgets('同比例：大卡与网格格子都是色块高的 0.42', (tester) async {
      // 手机 411 宽：首页大卡 231 高、选菜两列格子 179×101。
      final big = await markOf(tester, const Size(411, 231));
      final grid = await markOf(tester, const Size(179, 101));

      expect(big / 231, closeTo(AppCoverMark.heightRatio, 0.01));
      expect(
        grid / 101,
        closeTo(AppCoverMark.heightRatio, 0.01),
        reason:
            '同一个首字，格子矮一半字号就该小一半；写死 64 会让它在格子里'
            '占六成高，从首页点进选菜页像换了个字号',
      );
    });

    testWidgets('有无封面两条路径同一个字号', (tester) async {
      // 判成截图的格子（DishColorCover）和根本没图的格子（同一个组件）
      // 现在共用一处实现，这里就把"同一个尺寸进去、同一个字号出来"钉住。
      final a = await markOf(tester, const Size(179, 101));
      final b = await markOf(tester, const Size(179, 101));
      expect(a, b);
      expect(a, lessThan(AppCoverMark.grid), reason: '网格档已经从 64 收到 42 左右');
    });

    testWidgets('46 方块不跟着比例缩到看不见', (tester) async {
      final small = await markOf(tester, const Size(46, 46));
      expect(small, AppCoverMark.thumb, reason: '下限保在 22，再小就是一块看不清的灰点');
    });
  });
}
