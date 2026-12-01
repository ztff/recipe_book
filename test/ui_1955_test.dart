import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/today_pick.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/today_card.dart';

import 'support/test_cover.dart';

/// 1.9.55：今日卡给一条退路。
///
/// 1.9.1 起这张卡只推一道菜，规矩是"今天做过的 → 最久没做的 → 评分最高的"。
/// 规矩本身没错，错在只给一个答案：刷到今天不想吃的东西，用户只能自己去列表里挑，
/// 那这张卡就等于没用。这版把它从"一道菜"改成"一条队列"，队首不变，
/// 右上角多一枚「换一个」往下走一步。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1955_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings(defaultSort: 'name');
  });
  tearDownAll(() => appSettings.value = const AppSettings());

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

  /// 纯逻辑测试不需要真库：时间点要精确控制，直接造行更快也更稳。
  RecipeRow row(
    int id,
    String name, {
    int minutes = 20,
    DateTime? lastCookedAt,
    int? lastRating,
  }) => RecipeRow(
    id: id,
    name: name,
    searchKey: name,
    cuisine: '家常',
    taste: '咸鲜',
    difficulty: 1,
    minutes: minutes,
    servings: 2,
    tagsText: '',
    cookCount: lastCookedAt == null ? 0 : 1,
    lastCookedAt: lastCookedAt,
    lastRating: lastRating,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  Future<void> pumpCard(WidgetTester tester, Widget card) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox(width: 360, child: card)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('队列', () {
    test('今天做过的排第一，其次最久没做的，再是没做过的按评分', () {
      final today = row(1, '甲', lastCookedAt: DateTime(2026, 12, 1, 8));
      final oldest = row(2, '乙', lastCookedAt: DateTime(2026, 11, 1, 8));
      final recent = row(3, '丙', lastCookedAt: DateTime(2026, 11, 28, 8));
      final low = row(4, '丁', lastRating: 2);
      final high = row(5, '戊', lastRating: 5);

      final queue = todayQueue(
        [today, oldest, recent, low, high],
        clock: DateTime(2026, 12, 1, 12),
      )
          .map((r) => r.id)
          .toList();
      expect(queue, [1, 2, 3, 5, 4], reason: '今天 → 最久没做 → 评分高的先');
    });

    test('一道都没做过：按评分排，同分新的在前', () {
      final low = row(1, '低分', lastRating: 1);
      final high = row(2, '高分', lastRating: 5);
      final same1 = row(3, '同分一', lastRating: 3);
      final same2 = row(4, '同分二', lastRating: 3);

      final queue = todayQueue(
        [low, high, same1, same2],
        clock: DateTime(2026, 12, 1, 12),
      )
          .map((r) => r.id)
          .toList();
      expect(queue, [2, 4, 3, 1], reason: '同分时 id 大的（新的）在前');
    });

    test('今天做过的那几道：最近刚做的在前，顺序不随数据顺序变', () {
      final a = row(1, '甲', lastCookedAt: DateTime(2026, 12, 1, 8));
      final b = row(2, '乙', lastCookedAt: DateTime(2026, 12, 1, 11));
      final c = row(3, '丙', lastCookedAt: DateTime(2026, 12, 1, 10));

      final queue = todayQueue(
        [a, b, c],
        clock: DateTime(2026, 12, 1, 12),
      ).map((r) => r.id).toList();
      expect(queue, [2, 3, 1]);
    });

    test('跳过表里的不进候选，全跳过了返回 null', () {
      final a = row(1, '甲');
      final b = row(2, '乙');
      final queue = todayQueue([a, b], clock: DateTime(2026, 12, 1, 12));

      expect(nextInQueue(queue, <int>{})!.id, 2, reason: '无评分无记录时新的先');
      expect(nextInQueue(queue, {2})!.id, 1);
      expect(nextInQueue(queue, {1, 2}), isNull);
    });
  });

  group('理由文案', () {
    test('今天做过 / 昨天 / N 天 / 最近 / 还没做过', () {
      final now = DateTime(2026, 12, 1, 12);
      final today = row(1, '甲', minutes: 25, lastCookedAt: DateTime(2026, 12, 1, 8));
      final yesterday = row(2, '乙', minutes: 30, lastCookedAt: DateTime(2026, 11, 30, 8));
      final old = row(3, '丙', minutes: 90, lastCookedAt: DateTime(2026, 11, 20, 8));
      final justNow = row(4, '丁', minutes: 10, lastCookedAt: DateTime(2026, 12, 1, 11, 30));
      final never = row(5, '戊', minutes: 15);

      expect(todayReason(today, clock: now), '今天做过 · 用了 25 分钟');
      expect(todayReason(yesterday, clock: now), '昨天做过 · 30 分钟');
      expect(todayReason(old, clock: now), '11 天没做了 · 90 分钟');
      expect(todayReason(never, clock: now), '还没做过 · 15 分钟');
      // 同一天里再按一次（不足 24 小时但已经跨了天数）不该写「0 天没做了」
      expect(todayReason(justNow, clock: now), '今天做过 · 用了 10 分钟');
    });
  });

  group('卡片上的按钮', () {
    testWidgets('有图：右上角有「换一个」，点一下回调一次', (tester) async {
      final r = add('可乐鸡翅', cover: 'shuffle.jpg');
      var taps = 0;
      await pumpCard(
        tester,
        TodayCard(
          recipe: r,
          reason: '12 天没做了',
          onOpen: () {},
          onShuffle: () => taps++,
        ),
      );

      expect(find.text('今天做'), findsOneWidget);
      expect(find.text('换一个'), findsOneWidget);

      final card = tester.getRect(find.byType(TodayCard));
      final chip = tester.getRect(find.text('换一个'));
      expect(
        chip.center.dx,
        greaterThan(card.center.dx),
        reason: '「换一个」在右半边，和左上的「今天做」分属两个角',
      );
      expect(chip.center.dy, lessThan(card.top + 60), reason: '贴着顶边');

      await tester.tap(find.text('换一个'));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('没封面：纸面版同一角也有一枚', (tester) async {
      final r = add('蒸蛋');
      await pumpCard(
        tester,
        TodayCard(recipe: r, reason: '还没做过', onOpen: () {}, onShuffle: () {}),
      );

      expect(find.text('今天做'), findsOneWidget);
      expect(find.text('换一个'), findsOneWidget);
    });

    testWidgets('没有下一道时不给按钮', (tester) async {
      final r = add('唯一的菜', cover: 'only.jpg');
      await pumpCard(
        tester,
        TodayCard(recipe: r, reason: '还没做过', onOpen: () {}),
      );

      expect(find.text('换一个'), findsNothing, reason: '点了还是它，等于骗人');
      expect(find.text('今天做'), findsOneWidget);
    });
  });
}


