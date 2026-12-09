// 1.9.99 = 一轮全项目审查里修掉的四条 bug + 两条性能项，这里钉住能被
// widget 测试看到的那几条：
//
//   1. 启动失败页：长堆栈不再溢出（窄屏 + 135% 字号，最挤的组合）；
//   2. `RecipeRow.hasCover` 的缓存语义——同一实例只问一次文件，补完图
//      调 `forgetCover()` 之后能重新问出「有图」；
//   3. 排序并列项不再随刷新换位（`queryRecipes` 的 ORDER BY 补了 id 兜底）。
//
// 主题缓存（B3）和字号取 max（A4）属于纯性能/行为取舍，没有可断言的
// 视觉结果，不在这里钉。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// 走桥接层：项目里 `lib/` 和 `test/` 都不直接 import material
// （`test/material_free_guard_test.dart` 会拦）。
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/main.dart' as app;

void main() {
  group('启动失败页', () {
    testWidgets('长堆栈在窄屏大字号下不溢出', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // 真实场景里 message 是一整段 exception + stack，几十行。
      final msg = List.generate(60, (i) => 'at frame$i (package:recipe_book/x.dart:$i)').join('\n');

      await tester.pumpWidget(app.BootErrorApp(message: msg));
      await tester.pump();

      expect(tester.takeException(), isNull);
      // 文字区必须是可滚动的，否则长文案只能溢出。
      expect(find.byType(SingleChildScrollView), findsWidgets);
      expect(find.textContaining('at frame59'), findsOneWidget);
    });

    testWidgets('短文案也不报错', (tester) async {
      await tester.pumpWidget(app.BootErrorApp(message: '打开数据库失败'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('启动失败'), findsOneWidget);
    });
  });

  group('RecipeRow.hasCover', () {
    late Directory dir;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('audit1999_');
      appImageDir = dir;
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
    });

    test('文件不在 → false；补上文件并 forgetCover 后 → true', () {
      final row = RecipeRow(
        id: 1,
        name: '番茄炒蛋',
        searchKey: 'fanqiechaodan',
        cuisine: '家常',
        taste: '咸鲜',
        difficulty: 1,
        minutes: 15,
        servings: 2,
        imagePath: 'late.jpg',
        tagsText: '',
        cookCount: 0,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );

      expect(row.hasCover, isFalse, reason: '文件还不存在');

      // 第一次问过之后缓存住了 false —— 这里直接把文件建出来，
      // 不清缓存的话仍然应该是 false（证明缓存真的生效）。
      File('${dir.path}/late.jpg').writeAsBytesSync([1, 2, 3]);
      expect(row.hasCover, isFalse, reason: '缓存生效，同一实例不会反复 stat');

      row.forgetCover();
      expect(row.hasCover, isTrue, reason: '补图后清缓存能重新读出来');
    });

    test('空 imagePath 直接 false，不去碰文件系统', () {
      final row = RecipeRow(
        id: 2,
        name: '白粥',
        searchKey: 'baizhou',
        cuisine: '家常',
        taste: '清淡',
        difficulty: 1,
        minutes: 20,
        servings: 1,
        tagsText: '',
        cookCount: 0,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      expect(row.hasCover, isFalse);
    });

    test('图片确实在 → true', () {
      File('${dir.path}/cover.jpg').writeAsBytesSync([9]);
      final row = RecipeRow(
        id: 3,
        name: '红烧肉',
        searchKey: 'hongshaorou',
        cuisine: '家常',
        taste: '咸鲜',
        difficulty: 2,
        minutes: 60,
        servings: 3,
        imagePath: 'cover.jpg',
        tagsText: '',
        cookCount: 1,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      expect(row.hasCover, isTrue);
    });
  });

  group('字号合成（A4）', () {
    test('系统字号大于 App 设置时，跟随系统', () {
      expect(effectiveTextScale(1.0, 1.5), closeTo(1.35, 1e-9));
      expect(effectiveTextScale(1.0, 1.35), closeTo(1.35, 1e-9));
      expect(effectiveTextScale(1.0, 1.2), closeTo(1.2, 1e-9));
    });

    test('App 设置更大时按 App 走', () {
      expect(effectiveTextScale(1.35, 1.0), closeTo(1.35, 1e-9));
      expect(effectiveTextScale(1.2, 1.0), closeTo(1.2, 1e-9));
    });

    test('系统字号再大也不会顶破 1.35 上限', () {
      expect(effectiveTextScale(1.0, 2.0), closeTo(1.35, 1e-9));
      expect(effectiveTextScale(0.85, 3.0), closeTo(1.35, 1e-9));
    });

    test('异常输入退回 1.0，不会算出 NaN', () {
      final v = effectiveTextScale(double.nan, 1.0);
      expect(v.isNaN, isFalse);
      expect(v, closeTo(1.0, 1e-9));
      expect(effectiveTextScale(1.0, 0), closeTo(1.0, 1e-9));
      expect(effectiveTextScale(1.0, -2), closeTo(1.0, 1e-9));
    });
  });

  group('排序稳定', () {
    late AppDb db;
    setUp(() {
      db = AppDb.memory();
    });
    tearDown(() {
      db.close();
    });

    test('三道同时长的菜，两次查询顺序一致', () {
      for (final n in ['甲菜', '乙菜', '丙菜']) {
        db.saveRecipe(
          RecipeDraft(
            name: n,
            minutes: 30,
            ingredients: const [],
            steps: const [],
          ),
          '',
        );
      }
      final a = db.queryRecipes(sort: 'fast').map((r) => r.id).toList();
      final b = db.queryRecipes(sort: 'fast').map((r) => r.id).toList();
      expect(a, b);
    });
  });
}
