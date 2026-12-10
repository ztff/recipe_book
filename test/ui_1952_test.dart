import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/cover_badge.dart';
import 'package:recipe_book/widgets/recipe_card.dart';
import 'package:recipe_book/widgets/today_card.dart';

/// 1.9.52：今日卡和列表卡别再长成一个样。
///
/// 有封面的今日卡以前只有"照片 + 菜名 + 一句理由"，跟下面那张大图卡
/// 差不了多少，得读元信息才知道哪张是"今天"。这版给它左上角一枚墨底
/// 「今天做」，列表卡的角标留在右上角——同一个组件，两个角，两种意思。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1952_');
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

  Future<void> pumpCard(WidgetTester tester, Widget card) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(width: 360, child: card),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // ⚠️ 规格变更（1.9.123）：这条原来是「有图的今日卡：左上角一枚「今天做」」，
  // 断言徽章贴在左下角。改的不是断言松紧，是设计本身——那枚墨底徽章压在封面
  // 自带的大标题上，把标题头一个字吃掉（用户报的 U01b）。徽章撤掉，词挪到
  // 底部文字区第一行，和纸面版那行小字同一处。「没封面的今日卡」那条不受影响。
  testWidgets('有图的今日卡：「今天做」在文字区，封面左上不留角标', (tester) async {
    final r = add('a可乐鸡翅', cover: 'today.jpg');

    await pumpCard(
      tester,
      TodayCard(recipe: r, reason: '12 天没做了', onOpen: () {}),
    );

    expect(find.text('今天做'), findsOneWidget);
    expect(find.byType(CoverBadge), findsNothing);

    final card = tester.getRect(find.byType(TodayCard));
    final label = tester.getRect(find.text('今天做'));
    final name = tester.getRect(find.text('a可乐鸡翅'));
    expect(label.top - card.top, greaterThan(40), reason: '别回左上角去压封面标题');
    expect(label.bottom, lessThanOrEqualTo(name.top), reason: '读起来是「今天做 / 菜名 / 理由」');
  });

  testWidgets('列表卡：角标还在右上角，左上角是空的', (tester) async {
    final r = add('a可乐鸡翅', cover: 'list.jpg');
    db.markCooked(r.id, 5, null);
    final cooked = db.queryRecipes().firstWhere((x) => x.id == r.id);

    await pumpCard(tester, RecipeCard(recipe: cooked, onTap: () {}));

    expect(find.byType(CoverBadge), findsOneWidget);
    final card = tester.getRect(find.byType(RecipeCard));
    final badge = tester.getRect(find.byType(CoverBadge));
    expect(card.right - badge.right, lessThan(40));
    expect(badge.left - card.left, greaterThan(200), reason: '列表卡不该在左边出现角标');
  });

  testWidgets('没封面的今日卡仍是纸面版，左上角还是「今天做」', (tester) async {
    final r = add('b蒜蓉西兰花');

    await pumpCard(
      tester,
      TodayCard(recipe: r, reason: '还没做过', onOpen: () {}),
    );

    expect(find.text('今天做'), findsOneWidget);
    // 纸面版不放胶囊角标：纸底上再贴一层纸，只会多出一块影子
    expect(find.byType(CoverBadge), findsNothing);
    expect(find.text('还没拍照片'), findsNothing);
  });
}
