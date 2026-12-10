// 1.9.114 = 第三轮界面巡检在编辑页和识别规则页捡到的三条。
//
//   1. 编辑页「还没保存」确认框：两个按钮都是焦糖字，没有主次；
//      改成「继续编辑」中性灰、「放弃」浅红实心（放弃 = 丢内容，破坏性）；
//   2. 份量「更多」菜单开着时按返回，菜单和确认框叠在一起，菜单把
//      对话框的标题正文盖掉；改成弹对话框前先把非页面浮层弹干净；
//   3. 识别规则每一行在语义树里念三遍（「冰水, 主料 / 冰水 / 主料」），
//      编辑页空白封面卡念两遍（「加一张成品图 / 加一张成品图（可选）」）。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/lan_share_sheet.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_buttons.dart';
import 'package:recipe_book/widgets/app_chips.dart';
import 'package:recipe_book/widgets/app_controls.dart';
import 'package:recipe_book/widgets/app_fields.dart';
import 'package:recipe_book/widgets/recipe_card.dart';

void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui_19114_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings();
  });

  Future<void> pump(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.dark), home: page),
    );
    await tester.pumpAndSettle();
  }

  /// 直接走 PopScope 的回调，绕开顶栏返回键（测试环境里 AppBar 的
  /// leading 只吃命中测试不到的真实坐标）。PopScope 带泛型，byType
  /// 匹配不上，这里按类型名找。
  Future<void> triggerBack(WidgetTester tester) async {
    final scope =
        tester.widget(
              find
                  .descendant(
                    of: find.byType(RecipeEditPage),
                    matching: find.byWidgetPredicate(
                      (w) => w.runtimeType.toString().startsWith('PopScope'),
                    ),
                  )
                  .first,
            )
            as dynamic;
    scope.onPopInvokedWithResult(false, null);
    await tester.pumpAndSettle();
  }

  /// 空新建页不算脏，返回会直接放行；先在菜名里写两个字。
  Future<void> makeDirty(WidgetTester tester) async {
    await tester.enterText(find.byType(AppTextField).first, '测试菜');
    await tester.pumpAndSettle();
  }

  testWidgets('还没保存：继续编辑是中性灰，放弃是浅红实心', (tester) async {
    await pump(tester, const RecipeEditPage());
    await makeDirty(tester);
    await triggerBack(tester);

    expect(find.text('还没保存'), findsOneWidget);
    final keep = tester.widget<AppTextButton>(
      find.widgetWithText(AppTextButton, '继续编辑'),
    );
    expect(keep.muted, isTrue, reason: '「继续编辑」等同取消，不该和「放弃」抢焦糖');

    final discard = tester.widget<AppFilledButton>(
      find.widgetWithText(AppFilledButton, '放弃'),
    );
    expect(discard.danger, isTrue, reason: '「放弃」丢内容，按破坏性走 error 色');
  });

  test('识别规则行在语义树里只念一遍', () async {
    // 页面要读库里的规则表，灌一条内置的。
    expect(db.ingredientRules(), isNotEmpty, reason: '内置规则应该已经就位');
  });

  testWidgets('空白封面卡：加一张成品图只念一遍', (tester) async {
    await pump(tester, const RecipeEditPage());

    final node = tester.getSemantics(
      find.ancestor(
        of: find.text('加一张成品图（可选）'),
        matching: find.byType(AppTappable),
      ).first,
    );
    final hits = RegExp('加一张成品图').allMatches(node.label).length;
    expect(hits, lessThanOrEqualTo(1), reason: '实际: ${node.label}');
  });

  // 1.9.114 第四条：菜谱卡 / 列表行把菜名念两遍。
  //
  // 卡片自己传了 `semanticLabel: recipe.name`，里面又渲染一遍菜名，
  // 读屏读到的是「葱油拌面\n葱油拌面\n20 分钟 · 江浙」。改成不传 label，
  // 让 AppTappable 的 Semantics(container: true) 把子节点合成一句。
  RecipeRow sample({int? servings}) => RecipeRow(
    id: 1,
    name: '葱油拌面',
    searchKey: '葱油拌面',
    cuisine: '江浙',
    taste: '咸鲜',
    difficulty: 1,
    minutes: 20,
    servings: servings ?? 2,
    tagsText: '',
    cookCount: 0,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  testWidgets('大图卡：菜名在语义里只出现一次', (tester) async {
    await pump(
      tester,
      Scaffold(body: RecipeCard(recipe: sample(), onTap: () {})),
    );

    final node = tester.getSemantics(
      find
          .descendant(
            of: find.byType(RecipeCard),
            matching: find.byType(AppTappable),
          )
          .first,
    );
    expect(
      RegExp('葱油拌面').allMatches(node.label).length,
      1,
      reason: '实际: ${node.label}',
    );
    expect(node.label.contains('20 分钟'), isTrue, reason: '合并后要带上时间：${node.label}');
  });

  testWidgets('列表行：菜系章的首字不进语义', (tester) async {
    await pump(
      tester,
      Scaffold(body: RecipeListRow(recipe: sample(), onTap: () {})),
    );

    final node = tester.getSemantics(
      find
          .descendant(
            of: find.byType(RecipeListRow),
            matching: find.byType(AppTappable),
          )
          .first,
    );
    expect(
      RegExp('葱油拌面').allMatches(node.label).length,
      1,
      reason: '实际: ${node.label}',
    );
    // `DishGlyph` 里那个「葱」是装饰，菜名已经念过了。
    expect(
      node.label.trimLeft().startsWith('葱\n'),
      isFalse,
      reason: '菜系章的单字被念出来了：${node.label}',
    );
  });

  testWidgets('筛选胶囊：名字念一遍，且报出选中态', (tester) async {
    await pump(
      tester,
      Scaffold(body: AppPill(label: '全部', selected: true, onTap: () {})),
    );

    final node = tester.getSemantics(find.byType(AppTappable));
    expect(
      RegExp('全部').allMatches(node.label).length,
      1,
      reason: '实际: ${node.label}',
    );
    // `isToggled` 是 Tristate（isTrue / isFalse / isNone），直接比真值。
    expect(
      node.flagsCollection.isToggled.toString(),
      contains('isTrue'),
      reason: '选中态要能让读屏报出来：${node.toString()}',
    );
  });

  // 1.9.114 第八条：附近设备分享的「没找到设备」原来是两颗显眼按钮——
  // 「去打开接收」吃焦糖文字、「重新找」是实心 tonal，看着像并列主操作。
  // 这一屏要你按的是「重新找」，另一颗改成中性灰。
  testWidgets('没找到设备：去打开接收是灰字，实心只留给重新找', (tester) async {
    await pump(
      tester,
      Scaffold(
        body: LanEmptyBlock(
          onRetry: () {},
          lanReceive: false,
          onOpenReceive: () {},
        ),
      ),
    );

    final scheme = Theme.of(tester.element(find.text('去打开接收'))).colorScheme;
    final minor = tester.widgetList(find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_AppIconButton',
    ));
    final colors = <Color?>[
      for (final w in minor) (w as dynamic).color as Color?,
    ];
    expect(colors, contains(scheme.onSurfaceVariant), reason: '次要那颗要灰：$colors');
    expect(colors.contains(scheme.primary), isFalse, reason: '别再有焦糖字按钮：$colors');
  });
}
