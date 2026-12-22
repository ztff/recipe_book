// 1.9.135：
// 1. 导入链接的步骤原文（含作者手工对齐的一长串空格与换行）原样保留，不再压缩重排；
// 2. 「正文 + 长空格 + 【标签】」的排版行按原版意图渲染：正文整宽折行，标签贴
//    最后一行右侧，详情页与做菜页都是同一个结构；
// 3. 详情页把步骤逐个打勾做完后出现结算入口，走评分框记一笔（1.9.134 起）。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/step_text.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/cook/cook_mode_page.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';

/// 用与 Text 相同的样式和宽度重新排一遍，取最后一行宽度（测试字体是等宽 Ahem）。
double _lastLineWidth(Text text, double maxWidth) {
  final tp = TextPainter(
    text: TextSpan(text: text.data, style: text.style),
    textDirection: TextDirection.ltr,
    textScaler: text.textScaler ?? TextScaler.noScaling,
    maxLines: null,
  )..layout(maxWidth: maxWidth);
  final lines = tp.computeLineMetrics();
  final w = lines.isEmpty ? 0.0 : lines.last.width;
  tp.dispose();
  return w;
}

void main() {
  late int id;

  setUpAll(() {
    app.appDb = AppDb.memory();
  });

  setUp(() {
    appSettings.value = const AppSettings();
    appImageDir = Directory.systemTemp.createTempSync('ui_19134_');
    app.appDb.wipeAll();
  });

  const mainLine =
      '准备好的食材有——万能鱼香汁、腌好的肉丝、胡萝卜丝、青椒丝、木耳丝、葱块、还有忘记上镜的郫县豆瓣酱！';

  // 下厨房原版的排版：长空格把【万能鱼香汁】顶到行尾，用料行用空格对齐两列。
  const messyStep =
      '$mainLine'
      '                                                  【万能鱼香汁】\n'
      '醋          4勺\n'
      '糖          3-4勺\n'
      '生抽      1勺';

  int seed(String step) {
    return app.appDb.saveRecipe(
      RecipeDraft(
        name: '鱼香肉丝',
        ingredients: [DraftIngredient(name: '瘦肉丝', qty: 150, unit: '克')],
        steps: [DraftStep(text: step), DraftStep(text: '下锅炒匀。')],
      ),
      'yuxiang' + DateTime.now().microsecondsSinceEpoch.toString(),
    );
  }

  group('splitStepTagLine', () {
    test('只拆「正文 + 2 个以上空格 + 【标签】」的行，两列用料行与普通句子不拆', () {
      final s = splitStepTagLine('$mainLine     【万能鱼香汁】')!;
      expect(s.main, mainLine);
      expect(s.tag, '【万能鱼香汁】');
      expect(splitStepTagLine('醋          4勺'), isNull);
      expect(splitStepTagLine('普通的一句话。'), isNull);
      expect(splitStepTagLine('【万能鱼香汁】'), isNull);
      expect(splitStepTagLine('正文 【标签】'), isNull, reason: '单个空格是正常词距，不算手工对齐');
    });
  });

  testWidgets('步骤原文空白与换行原样保留；详情页 / 做菜页按原版结构排版（标签贴右，不折断）', (tester) async {
    id = seed(messyStep);
    final d = app.appDb.detail(id)!;
    expect(d.steps.first.text, messyStep, reason: '导入原文原样保留，不压缩空格');
    expect(d.steps.first.text.contains('  '), isTrue);

    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    // 详情页
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: RecipeDetailPage(recipeId: id),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('醋          4勺'), findsOneWidget, reason: '两列用料行的空格原样保留');
    final detailMain = find.text(mainLine);
    final detailTag = find.text('【万能鱼香汁】');
    expect(detailMain, findsOneWidget);
    expect(detailTag, findsOneWidget);
    expect(
      tester.getTopRight(detailTag).dx,
      closeTo(tester.getTopRight(detailMain).dx, 0.6),
      reason: '标签贴正文区域右缘（原版在行尾右侧）',
    );
    // 标签与正文最后一行在同一行，且不叠字
    final mainRect = tester.getRect(detailMain);
    final tagRect = tester.getRect(detailTag);
    final lastLineW = _lastLineWidth(tester.widget<Text>(detailMain), mainRect.width);
    expect(tagRect.left, greaterThanOrEqualTo(mainRect.left + lastLineW), reason: '标签不盖住正文');
    expect(tagRect.bottom, closeTo(mainRect.bottom, 1), reason: '标签落在正文最后一行的高度上');
    
    // 编辑页：原文原样进输入框，内容宽度和详情页正文一致
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: RecipeEditPage(recipeId: id),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -1400));
    await tester.pumpAndSettle();
    final editField = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .firstWhere((e) => e.controller.text.contains('鱼香汁'));
    expect(editField.controller.text, messyStep);
    expect(
      tester.getSize(find.byWidget(editField)).width,
      closeTo(mainRect.width, 0.6),
      reason: '编辑页输入框内容宽度 = 详情页步骤正文宽度（同字号下折行一致）',
    );

    // 做菜页（「开始烹饪」那页）
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: CookModePage(detail: app.appDb.detail(id)!),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('醋          4勺'), findsOneWidget);
    final cookMain = find.text(mainLine);
    final cookTag = find.text('【万能鱼香汁】');
    expect(cookMain, findsOneWidget);
    expect(cookTag, findsOneWidget);
    expect(
      tester.getTopRight(cookTag).dx,
      closeTo(tester.getTopRight(cookMain).dx, 0.6),
      reason: '做菜页标签同样贴正文区域右缘，不会从「【万能鱼香 / 汁】」中间断开',
    );
  });

  testWidgets('详情页全部打勾 → 出现结算入口 → 打分记录 → 次数 +1、记录刷新、勾清空', (tester) async {
    id = seed('切丝备用。');
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: RecipeDetailPage(recipeId: id),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('做完了 · 记下这次'), findsNothing);
    expect(find.text('左滑步骤可打勾'), findsOneWidget);

    await tester.drag(find.text('切丝备用。'), const Offset(-70, 0));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('做完了 · 记下这次'), findsNothing, reason: '没做完不给结算入口');

    await tester.ensureVisible(find.text('下锅炒匀。'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('下锅炒匀。'), const Offset(-70, 0));
    await tester.pumpAndSettle();
    expect(find.text('2/2'), findsOneWidget);
    expect(find.text('2 步都做完了'), findsOneWidget);
    expect(find.text('做完了 · 记下这次'), findsOneWidget);

    await tester.ensureVisible(find.text('做完了 · 记下这次'));
    await tester.tap(find.text('做完了 · 记下这次'));
    await tester.pumpAndSettle();
    expect(find.text('这次做得怎么样？'), findsOneWidget);

    // 点亮第 4 颗星再点「记录」
    await tester.tap(find.byIcon(Icons.star_outline_rounded).at(3));
    await tester.pump();
    await tester.tap(find.text('记录'));
    await tester.pumpAndSettle();

    final after = app.appDb.detail(id)!;
    expect(after.logs.length, 1);
    expect(after.logs.first.rating, 4);
    expect(after.recipe.cookCount, 1);

    // 结算后：勾清空、结算入口收起、做过的记录出现
    expect(find.text('左滑步骤可打勾'), findsOneWidget);
    expect(find.text('做完了 · 记下这次'), findsNothing);
    expect(find.text('做过的记录'), findsOneWidget);
  });

  testWidgets('详情页结算点「跳过」：次数照记，不写评分', (tester) async {
    id = seed('切丝备用。');
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: RecipeDetailPage(recipeId: id),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.text('切丝备用。'), const Offset(-70, 0));
    await tester.pumpAndSettle();
    await tester.drag(find.text('下锅炒匀。'), const Offset(-70, 0));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('做完了 · 记下这次'));
    await tester.tap(find.text('做完了 · 记下这次'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跳过'));
    await tester.pumpAndSettle();

    final after = app.appDb.detail(id)!;
    expect(after.logs.length, 1);
    expect(after.logs.first.rating, isNull);
    expect(after.recipe.cookCount, 1);
  });
}