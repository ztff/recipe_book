// 1.9.112 = 第三轮界面巡检收口的四条确定性缺陷。
//
// 巡检覆盖：关于页、排序弹层、选菜页二级（采购清单）、统计页二级（有数据态）。
// 四条钉在这里：
//   1. 采购清单「收起本单」把整块清单一起收了，只剩一张空卡和一屏空白；
//   2. 三处破坏性确认框的主按钮是焦糖，跟「好」「生成清单」一模一样；
//   3. 打分弹窗五颗星完全没有语义，读屏点不出来；
//   4. 清单行有两个重合的语义焦点，第一个是「删掉 X」，双击就删。

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/cook/cook_mode_page.dart';
import 'package:recipe_book/features/settings/data_settings_page.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_buttons.dart';
import 'package:recipe_book/widgets/swipe_actions.dart';

void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui_19112_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings();
  });

  Future<void> pumpShopping(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const ShoppingPage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpDataSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const DataSettingsPage(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// 造一单：一道菜三样料，菜名和料名不重名，免得 find.text 撞车。
  int seedPlan() {
    final id = db.saveRecipe(
      RecipeDraft(
        name: '红烧排骨',
        ingredients: [
          DraftIngredient(name: '猪肋排', qty: 500, unit: '克'),
          DraftIngredient(name: '嫩豆腐', qty: 400, unit: '克'),
        ],
        steps: [DraftStep(text: '焯水')],
      ),
      'hspaigu',
    );
    db.replaceShopping(
      [
        (name: '猪肋排', qty: 500, unit: '克', group: 0),
        (name: '嫩豆腐', qty: 400, unit: '克', group: 0),
        (name: '生抽', qty: 3, unit: '汤匙', group: 2),
      ],
      dishes: [(recipeId: id, name: '红烧排骨', servings: 2)],
    );
    return id;
  }

  testWidgets('收起本单只收菜名，清单里的料一条都不少', (tester) async {
    seedPlan();
    await pumpShopping(tester);

    // 展开态：菜名逐道列出（带「2 人份」），清单三组在下面
    expect(find.text('2 人份'), findsOneWidget);
    expect(find.text('猪肋排'), findsWidgets);

    await tester.tap(find.text('收起'));
    await tester.pumpAndSettle();

    expect(find.text('展开'), findsOneWidget);
    expect(find.text('2 人份'), findsNothing, reason: '逐道菜名那一行收起来了');

    // 关键：清单还在。1.9.112 之前这三条连同「清单」标题一起消失。
    expect(find.text('清单'), findsOneWidget);
    expect(find.text('嫩豆腐'), findsOneWidget, reason: '收起本单不能把料也收掉');
    expect(find.text('生抽'), findsOneWidget);
    expect(find.text('加一项'), findsOneWidget);
  });

  testWidgets('清空清单的确认按钮走 error，不是焦糖', (tester) async {
    seedPlan();
    await pumpShopping(tester);

    // ⚠️ 规格变更（1.9.124 批二 U13）：顶栏那颗从 delete_sweep_outlined 换成
    // remove_shopping_cart_outlined —— 前者的方框形状和清单里的勾选框太像。
    await tester.tap(find.byIcon(Icons.remove_shopping_cart_outlined));
    await tester.pumpAndSettle();

    final btn = tester.widget<AppFilledButton>(
      find.widgetWithText(AppFilledButton, '清空'),
    );
    expect(btn.danger, isTrue, reason: '破坏性动作不能和「好」同色');
  });

  testWidgets('备份页的清空、重置两个确认按钮都走 error', (tester) async {
    await pumpDataSettings(tester);

    await tester.tap(find.text('清空全部数据'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AppFilledButton>(find.widgetWithText(AppFilledButton, '清空'))
          .danger,
      isTrue,
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('恢复示例菜谱'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AppFilledButton>(find.widgetWithText(AppFilledButton, '重置'))
          .danger,
      isTrue,
    );
  });

  testWidgets('打分弹窗五颗星各带「N 分」语义，点下去是选中态', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final id = db.saveRecipe(
      RecipeDraft(
        name: '葱油拌面',
        ingredients: [DraftIngredient(name: '面', qty: 200, unit: '克')],
        steps: [DraftStep(text: '煮面')],
      ),
      'congyou',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: CookModePage(detail: db.detail(id)!),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('做完了'));
    await tester.pumpAndSettle();

    final handle = tester.ensureSemantics();
    for (var i = 1; i <= 5; i++) {
      expect(
        find.bySemanticsLabel('$i 分'),
        findsOneWidget,
        reason: '第 $i 颗星读屏念不出来就点不了',
      );
    }

    await tester.tap(find.bySemanticsLabel('4 分'));
    await tester.pumpAndSettle();
    final node = tester.getSemantics(find.bySemanticsLabel('4 分'));
    expect(node.flagsCollection.isSelected, ui.Tristate.isTrue);
    expect(node.flagsCollection.isButton, isTrue);
    handle.dispose();
  });

  testWidgets('合上时删除不是独立按钮，而是挂在行上的自定义动作', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      Theme(
        data: buildTheme(Brightness.dark),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 320,
              height: 120,
              child: SwipeActions(
                actionWidth: 76,
                semanticLabel: '删掉 嫩豆腐',
                action: const SwipeActionButton(
                  icon: Icons.delete_outline,
                  label: '删掉',
                  compact: true,
                ),
                onAction: () {},
                child: const ColoredBox(color: Color(0xFF000000)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 旧实现里这一层是 Positioned.fill + button:true，读屏第一个焦点就是它。
    expect(
      find.bySemanticsLabel('删掉 嫩豆腐'),
      findsNothing,
      reason: '删除不能再作为铺满整行的独立节点出现',
    );

    // MergeSemantics 那一层就是行节点：删除动作必须作为自定义动作挂在它上面。
    final row = tester.getSemantics(
      find.descendant(
        of: find.byType(SwipeActions),
        matching: find.byType(MergeSemantics),
      ),
    );
    expect(
      row.getSemanticsData().customSemanticsActionIds,
      hasLength(1),
      reason: '动作要挂在行节点上，读屏从「操作」菜单里才删得掉',
    );
    handle.dispose();
  });
}
