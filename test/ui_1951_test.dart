import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/pick_tab_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/app_chips.dart';

/// 1.9.51：份量条从"说明 + 胶囊"两层压成一层。
///
/// 那句「点选的菜按原份量 / 按 4 人份」其实是在复述胶囊的选中状态，
/// 却占掉整层高度，顶部因此堆成三层。现在说明压成行首标签，
/// 「原份量」也做成能点的胶囊——状态看得见，回原份量也不用先点掉再猜。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1951_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings(defaultSort: 'recent');
  });
  tearDownAll(() => appSettings.value = const AppSettings());

  void add(String name) {
    db.saveRecipe(
      RecipeDraft(
        name: name,
        servings: 2,
        ingredients: [DraftIngredient(name: '盐', qty: 3, unit: '克')],
        steps: [DraftStep(text: '随便做')],
      ),
      '',
    );
  }

  bool selected(WidgetTester tester, String label) => tester
      .widget<AppChoiceChip>(find.widgetWithText(AppChoiceChip, label))
      .selected;

  Future<void> pumpPick(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: PickTabPage()));
    await tester.pumpAndSettle();
  }

  testWidgets('首屏：说明没了，份量那排不要再挂行首标签，「原份量」是选中态', (tester) async {
    add('红烧排骨');

    await pumpPick(tester);

    // 1.9.114：行首标签整个去掉——「按」像被截断，补成「份量」又会把
    // 「6 人份」顶出 392dp 的屏外。四枚胶囊自带「人份」，不需要标签。
    expect(find.text('按'), findsNothing);
    expect(find.text('份量'), findsNothing);
    expect(selected(tester, '原份量'), isTrue);
    for (final n in [2, 4, 6]) {
      expect(selected(tester, n.toString() + ' 人份'), isFalse);
    }
    // 旧的那行复述文案不该再回来
    expect(find.text('点选的菜按原份量'), findsNothing);
  });

  testWidgets('点「4 人份」是选中它，点「原份量」才退回去', (tester) async {
    add('红烧排骨');

    await pumpPick(tester);

    await tester.tap(find.text('4 人份'));
    await tester.pumpAndSettle();
    expect(selected(tester, '4 人份'), isTrue);
    expect(selected(tester, '原份量'), isFalse);
    expect(find.text('按'), findsNothing);

    await tester.tap(find.text('原份量'));
    await tester.pumpAndSettle();
    expect(selected(tester, '原份量'), isTrue);
    expect(selected(tester, '4 人份'), isFalse);
  });

  testWidgets('排序那排留着行首标签，份量那排不挂', (tester) async {
    add('红烧排骨');

    await pumpPick(tester);

    // 1.9.114：份量那排自带「人份」，不再挂标签；排序那排离开「排序」
    // 两个字就看不出是一组什么，标签留着。
    expect(find.text('按'), findsNothing);
    expect(find.text('份量'), findsNothing);
    expect(find.text('排序'), findsOneWidget);
    // 排序那排仍是三个
    for (final s in ['最近', '常做', '高分']) {
      expect(find.text(s), findsOneWidget);
    }
  });

  testWidgets('按 4 人份选中一道菜，底部合计跟着走', (tester) async {
    add('红烧排骨');

    await pumpPick(tester);

    await tester.tap(find.text('4 人份'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('红烧排骨'));
    await tester.pumpAndSettle();
    expect(find.text('本单 1 道 · 共 4 人份'), findsOneWidget);
  });
}

