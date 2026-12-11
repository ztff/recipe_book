import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/stats/stats_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 1.9.80：主流程四页复核（10 详情 / 11 编辑 / 13 采购清单 / 14 统计）。
///
/// 1. 统计页零记录那张引导卡：正文第一句「这本已经记了 8 道」和正上方网格
///    里的「8 道菜谱」是同一件事说两遍；删掉以后剩下 43 个字，135% 下折成
///    三行，最后一行只剩「的是哪道。」——一个字被拆到下一行，底下孤零零一行。
///    收成一句 30 字，两行放完。
/// 2. 详情页没封面时，「补一张封面」是焦糖文字按钮，和底部「开始烹饪」
///    同屏两处焦糖。焦糖只给这一屏要你按的那一个（1.9.61），这里改墨灰。
void main() {
  setUpAll(() async {
    app.appDb = AppDb.memory();
    await ensureSeed(app.appDb);
    appImageDir = Directory.systemTemp.createTempSync('ui1980_');
  });
  setUp(() {
    appSettings.value = const AppSettings().copyWith(textScale: 1.35);
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  const noCookBody =
      '挑一道做完，这里就会记下：\n做过几次、平均几分、最常做的是哪道。';

  test('引导卡正文两行，每行不超过 18 个字', () {
    final lines = noCookBody.split('\n');
    expect(lines, hasLength(2), reason: '一句一行的硬换行，别让中文自己折');
    for (final line in lines) {
      expect(
        line.runes.length,
        lessThanOrEqualTo(18),
        reason: '135% 下一行约 18.5 个字，「$line」${line.runes.length} 字会再折',
      );
    }
  });

  testWidgets('统计页：引导卡不再重复网格里的菜谱数', (tester) async {
    await pumpPage(tester, const StatsPage());
    expect(tester.takeException(), isNull);

    // ⚠️ 规格变更（1.9.126 U20o）：标题从「还没有做过菜」改成「做完第一道就有数了」。
    // 原来这条测的是"别再重复菜谱数"，改标题是同一件事往下再走一步：
    // 连"还没做过"这句陈述也不重复了——矩阵第一行就摆着「0 次 · 做过」。
    expect(find.text('做完第一道就有数了'), findsOneWidget);
    expect(
      find.textContaining('这本已经记了'),
      findsNothing,
      reason: '正上方网格已经在写「8 道菜谱」，这里再说一遍是同一个词说两次',
    );
    expect(find.text(noCookBody), findsOneWidget);
    expect(find.text('去做第一道菜'), findsOneWidget);
  });

  testWidgets('详情页：没封面时「补一张封面」不是焦糖', (tester) async {
    final plain = app.appDb
        .queryRecipes()
        .firstWhere((r) => r.name != '葱油拌面');
    await pumpPage(tester, RecipeDetailPage(recipeId: plain.id));
    expect(tester.takeException(), isNull);

    final label = find.text('补一张封面');
    expect(label, findsOneWidget, reason: '这道菜没有封面，该给一条补图的入口');

    final scheme = Theme.of(tester.element(label)).colorScheme;
    final button = tester.widget<M3EButton>(
      find.ancestor(of: label, matching: find.byType(M3EButton)).first,
    );
    expect(
      button.decoration?.foregroundColor?.resolve(<WidgetState>{}),
      scheme.onSurfaceVariant,
      reason: '这一屏的焦糖已经给了底部「开始烹饪」',
    );
  });
}
