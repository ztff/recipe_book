// 1.9.119：一轮 135% 巡检（19 页）翻出来的五处，都是"看着别扭"那一类，
// 但每一处都有实测数字：
//
//   1. 统计页六格：「暂无」比隔壁的「0 天」低一档，基线差 31px（图 14-统计）；
//   2. 选菜页空本单：「追加 / 生成清单」是灰的但在位——一屏两个点不动的按钮；
//   3. 「今天吃什么」弹层：「换一批」和「就这些」同是焦糖，两个都在喊按我；
//   4. 设置首页：「外观与列表」副标题 135% 下被省略号吃掉，只剩「…默认排序 最近…」；
//   5. 外观页：字号行尾写的是滑块值（App 设定），而整页按「取较大者」渲染——
//      系统 135% + App 100% 时，页面写着 100%、字却全是 135% 的。
//
// 这一批不改任何布局骨架，只把"说的"和"做的"对齐。

import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/appearance_settings_page.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/features/stats/stats_page.dart';
import 'package:recipe_book/data/seed.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

int _dish(AppDb db, String name, int servings) => db.saveRecipe(
  RecipeDraft(
    name: name,
    servings: servings,
    ingredients: [DraftIngredient(name: '料$name', qty: 500, unit: '克')],
    steps: [DraftStep(text: '做')],
  ),
  name,
);

Future<void> _pump(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(theme: buildTheme(Brightness.dark), home: page),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// 只取第一段，`content-desc` 那种多行串在单测里不会出现。
Color? _textColor(WidgetTester tester, String label) {
  final rich = tester.widget<RichText>(
    find
        .descendant(of: find.text(label), matching: find.byType(RichText))
        .first,
  );
  return rich.text.style?.color;
}

void main() {
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings();
  });

  group('统计页：空位和真数字坐在同一条基线上', () {
    // 六格要成立，库里得有菜（种子 8 道、0 次记录）。
    setUp(() async => reseed(db));

    testWidgets('「暂无」的行盒和数字位等高', (tester) async {
      await _pump(tester, const StatsPage());

      expect(find.text('暂无'), findsNWidgets(3));
      final t = tester.widget<Text>(find.text('暂无').first);
      final box = (t.style!.height!) * (t.style!.fontSize!);
      // 数字位的高度就是 title × titleHeight；行盒不等高，字就会被 Row 居中，
      // 和隔壁 baseline 排的数字错开半行（1.9.118 实测 31px）。
      expect(
        box,
        closeTo(AppType.title * AppType.titleHeight, 0.01),
        reason: '空位的行盒必须和数字位一样高，否则基线对不上',
      );
    });

    testWidgets('字号还是 13、颜色还是灰：对齐不靠放大', (tester) async {
      await _pump(tester, const StatsPage());

      final t = tester.widget<Text>(find.text('暂无').first);
      expect(t.style!.fontSize, AppType.caption);
      final scheme = Theme.of(tester.element(find.text('暂无').first))
          .colorScheme;
      expect(t.style!.color, scheme.onSurfaceVariant);
    });
  });

  // ⚠️ 规格变更（1.9.124 批二 U12）：空态底栏从"两句并排"收成一句。
  // 原来左边写「本单还没挑」、右边补一句「点一道菜，加进本单」，同色同档，
  // 带方向的那句反而在最不显眼的位置。现在左边直接就是那句方向，右边不再出字。
  group('选菜页：本单空着时不给死按钮', () {
    testWidgets('空本单只留一句方向，两颗按钮都不在', (tester) async {
      _dish(db, '葱油拌面', 2);
      await _pump(tester, const PickTabPage());

      expect(find.text('点一道菜，加进本单'), findsOneWidget);
      expect(find.text('本单还没挑'), findsNothing, reason: '不再和一个方向句并排');
      expect(find.text('追加'), findsNothing, reason: '空态不该摆一颗点不动的按钮');
      expect(find.text('生成清单'), findsNothing);
    });

    testWidgets('挑了一道之后两颗按钮回来，方向那句让位', (tester) async {
      _dish(db, '葱油拌面', 2);
      await _pump(tester, const PickTabPage());

      await tester.tap(find.text('葱油拌面').last);
      await tester.pump();

      expect(find.text('点一道菜，加进本单'), findsNothing);
      expect(find.text('追加'), findsOneWidget);
      expect(find.text('生成清单'), findsOneWidget);
      expect(find.text('本单 1 道 · 共 2 人份'), findsOneWidget);
    });
  });

  group('今天吃什么：一屏只有一个焦糖', () {
    testWidgets('「换一批」退回墨色，「就这些」才是焦糖', (tester) async {
      _dish(db, '葱油拌面', 2);
      await _pump(tester, const PickTabPage());
      await tester.tap(find.text('今天吃什么'));
      await tester.pumpAndSettle();

      final scheme = Theme.of(tester.element(find.text('换一批'))).colorScheme;
      expect(
        _textColor(tester, '换一批'),
        scheme.onSurface,
        reason: '备选动作退回墨色，同 1.9.90 的「调整 / 框选」',
      );
      expect(_textColor(tester, '换一批'), isNot(scheme.primary));
      expect(
        _textColor(tester, '就这些'),
        scheme.onPrimary,
        reason: '实心焦糖按钮上的字仍是 onPrimary',
      );
    });
  });

  group('设置首页：副标题不再被省略号吃掉', () {
    testWidgets('「外观」那行只写主题 · 字号，不再带排序（1.9.132）', (tester) async {
      await _pump(tester, const SettingsPage());

      final sub = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .firstWhere((t) => t.contains('字号'), orElse: () => '');
      expect(sub, isNotEmpty);
      expect(sub, contains('跟随系统'));
      expect(sub, contains('字号 100%'));
      // 1.9.132：排序设置从外观页删掉，副标题不再带排序名
      expect(sub, isNot(contains('最近更新')));
      expect(sub, isNot(contains('默认排序')));
    });
  });

  group('外观页：字号行写生效值，不写滑块值', () {
    testWidgets('系统 135% + App 100%：行尾 135%，并说明是系统那档在起作用', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.35;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      appSettings.value = appSettings.value.copyWith(textScale: 1.0);

      await _pump(tester, const AppearanceSettingsPage());

      expect(
        tester.widget<Text>(find.text('135%')).style?.fontSize,
        isNotNull,
        reason: '行尾要写生效值 135%，而不是滑块值 100%',
      );
      expect(find.text('100%'), findsNothing, reason: '写 100% 就是这条 bug 本身');
      expect(find.textContaining('系统字号 135%'), findsOneWidget);
    });

    testWidgets('两边一致时不啰嗦那半句', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.35;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      appSettings.value = appSettings.value.copyWith(textScale: 1.35);

      await _pump(tester, const AppearanceSettingsPage());

      expect(find.text('135%'), findsOneWidget);
      expect(find.textContaining('系统字号'), findsNothing);
    });
  });
}
