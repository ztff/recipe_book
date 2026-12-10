import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/settings/ingredient_rules_page.dart';
import 'package:recipe_book/features/settings/recognition_settings_page.dart';
import 'package:recipe_book/features/settings/settings_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_controls.dart';

/// 1.9.115 界面巡检的第二批（第 4–7 条）。
///
/// 三条都出自「眼睛看得见但代码里不显眼」的地方：
/// 1. 列表页手选的排序只活到下次启动——`_sort` 是页面状态，没写回默认排序；
/// 2. 识别设置页三行的读屏语义念两遍——M3E 的 headline 和 supportingText
///    各自上报一次，没给整行 label；
/// 3. 设置首页的分组标题会被邻接的行吞掉——这些行只是裸 Text，语义树里
///    「其他」和「关于」是同一个节点；
/// 4. 识别规则页的「+」原来在右下角 FAB 上，常驻压住每行右侧的开关。
void main() {
  late Directory tmp;

  setUpAll(() {
    app.appDb = AppDb.memory();
    tmp = Directory.systemTemp.createTempSync('ui19115_');
    appImageDir = Directory(p.join(tmp.path, 'images'))
      ..createSync(recursive: true);
    app.appDb.resetIngredientRules();
  });

  tearDownAll(() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
  }

  testWidgets('识别设置页三行各自只有一句语义，不念两遍', (tester) async {
    phone(tester);
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(const MaterialApp(home: RecognitionSettingsPage()));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('识别规则，哪些算调料、按什么勺算'), findsOneWidget);
    expect(find.bySemanticsLabel('重新套用规则，按当前规则重排用料分组'), findsOneWidget);
    // 语义里不能再出现"半句"——M3E 的两个文本节点如果还独立上报，这里会命中
    expect(find.bySemanticsLabel('哪些算调料、按什么勺算'), findsNothing);
    handle.dispose();
  });

  testWidgets('设置首页每行是独立节点，分组标题不被「关于」吞掉', (tester) async {
    phone(tester);
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pumpAndSettle();

    // 行本身：一句整标签
    expect(
      find.bySemanticsLabel('关于，版本、获取更新、离线说明'),
      findsOneWidget,
    );
    // 分组标题必须自己是一个节点，不能是"其他 关于 版本…"那种连读
    expect(find.bySemanticsLabel('其他'), findsOneWidget);
    expect(find.bySemanticsLabel('界面'), findsOneWidget);
    expect(find.bySemanticsLabel('数据'), findsOneWidget);

    // 每行的副标题也进整标签了，不该再单独出现一个只有副标题的节点
    expect(find.bySemanticsLabel('版本、获取更新、离线说明'), findsNothing);
    handle.dispose();
  });

  testWidgets('识别规则页的加号在顶栏，右下角不再有常驻按钮', (tester) async {
    phone(tester);
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(const MaterialApp(home: IngredientRulesPage()));
    await tester.pumpAndSettle();

    // 顶栏里找得到「加一条规则」（AppIconButton 的 tooltip 同时也是一条语义）
    expect(
      find.bySemanticsLabel('加一条规则'),
      findsOneWidget,
      reason: 'FAB 挪进顶栏后要靠这条语义认出它',
    );
    expect(find.byIcon(Icons.add), findsOneWidget);

    // 页面里不该再有浮起来的圆角方块（AppFab 的位置就是右下角那颗）
    expect(
      find.byType(AppFab),
      findsNothing,
      reason: 'FAB 常驻右下角会压住每行右侧的开关（见 1.9.115 巡检截图）',
    );
    handle.dispose();
  });

  group('排序要落库', () {
    test('写回默认排序能存进设置表', () {
      app.appDb = AppDb.memory();
      updateSettings(const AppSettings().copyWith(defaultSort: 'name'));

      expect(appSettings.value.defaultSort, 'name');
      expect(
        AppSettings.load(app.appDb).defaultSort,
        'name',
        reason: '只改内存的话，重启就回到「最近更新」了',
      );

      updateSettings(const AppSettings());
      appSettings.value = const AppSettings();
    });

    test('列表页手选排序走的是落库那条路，不是只 setState', () {
      final src =
          File('lib/features/recipes/recipe_list_page.dart').readAsStringSync();
      expect(
        src.contains("onSelected: (v) => _pickSort(v)"),
        isTrue,
        reason: '菜单回调必须经过 _pickSort',
      );
      expect(
        src.contains('updateSettings(appSettings.value.copyWith(defaultSort: v))'),
        isTrue,
        reason: '_pickSort 里要写回默认排序，否则设置页那行永远写「最近更新」',
      );
    });
  });
}
