// 1.9.113 = 1.9.112 之后补的两处收口。
//
//   1. 同名不同单位（食用油 60 毫升 / 3 汤匙）在清单上并成一条，
//      另一个单位的量写成名字下面的副标题「另有 3 汤匙」；
//   2. 确认框里的「取消」不再吃焦糖——主按钮实心、取消中性灰。
//
// 合并键从「名称 + 单位」改成「名称」，但单位之间没有换算关系
// （毫升 ↔ 汤匙），所以量不硬加，只并排成一行、各说各的。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_buttons.dart';

void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui_19113_');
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

  test('同名不同单位并成一条，另一个单位写进副标题', () {
    db.replaceShopping([
      (name: '食用油', qty: 60, unit: '毫升', group: 2),
      (name: '食用油', qty: 3, unit: '汤匙', group: 2),
    ]);

    final rows = db.shoppingItems();
    expect(rows.length, 1, reason: '一瓶油不该在清单上占两行');
    expect(rows.single.qty, 60, reason: '主量取先出现的那条，不换算也不相加');
    expect(rows.single.unit, '毫升');
    expect(rows.single.note, '另有 3 汤匙');
  });

  test('同名同单位照旧相加，不产生副标题', () {
    db.replaceShopping([
      (name: '猪肋排', qty: 500, unit: '克', group: 0),
      (name: '猪肋排', qty: 300, unit: '克', group: 0),
    ]);

    final rows = db.shoppingItems();
    expect(rows.length, 1);
    expect(rows.single.qty, 800);
    expect(rows.single.note, isNull);
  });

  test('模糊量也能进副标题，两种以上用顿号连起来', () {
    db.replaceShopping([
      (name: '盐', qty: 5, unit: '克', group: 2),
      (name: '盐', qty: null, unit: '适量', group: 2),
      (name: '盐', qty: 1, unit: '茶匙', group: 2),
    ]);

    final rows = db.shoppingItems();
    expect(rows.length, 1);
    expect(rows.single.note, '另有 适量、1 茶匙');
  });

  test('追加同名不同单位不新增行，只补副标题', () {
    db.replaceShopping([(name: '食用油', qty: 60, unit: '毫升', group: 2)]);

    final r = db.appendShopping([
      (name: '食用油', qty: 2, unit: '汤匙', group: 2),
      (name: '可乐', qty: 330, unit: '毫升', group: 2),
    ]);

    expect(r.added, 1, reason: '只有可乐是新的一行');
    expect(r.merged, 1);
    final rows = db.shoppingItems();
    expect(rows.length, 2);
    final oil = rows.firstWhere((e) => e.name == '食用油');
    expect(oil.qty, 60, reason: '单位不同不能加到主量上');
    expect(oil.note, '另有 2 汤匙');
  });

  test('手工改过一行，副标题就清掉', () {
    db.replaceShopping([
      (name: '食用油', qty: 60, unit: '毫升', group: 2),
      (name: '食用油', qty: 3, unit: '汤匙', group: 2),
    ]);
    final id = db.shoppingItems().single.id;

    db.updateShoppingItem(id, qty: 100);
    expect(db.shoppingItems().single.note, isNull, reason: '以手工改的为准');
  });

  testWidgets('清单行把副标题显示在名字下面', (tester) async {
    db.replaceShopping([
      (name: '食用油', qty: 60, unit: '毫升', group: 2),
      (name: '食用油', qty: 3, unit: '汤匙', group: 2),
    ]);
    await pumpShopping(tester);

    expect(find.text('食用油'), findsOneWidget);
    expect(find.text('另有 3 汤匙'), findsOneWidget);
    expect(find.text('60 毫升'), findsOneWidget);
  });

  testWidgets('确认框的取消是中性灰，主按钮才是实心', (tester) async {
    db.replaceShopping([(name: '猪肋排', qty: 500, unit: '克', group: 0)]);
    await pumpShopping(tester);

    // ⚠️ 规格变更（1.9.124 批二 U13）：图标换成 remove_shopping_cart_outlined。
    await tester.tap(find.byIcon(Icons.remove_shopping_cart_outlined));
    await tester.pumpAndSettle();

    final cancel = tester.widget<AppTextButton>(
      find.widgetWithText(AppTextButton, '取消'),
    );
    expect(cancel.muted, isTrue, reason: '取消不该和「清空」抢同一个色相');
    expect(
      tester
          .widget<AppFilledButton>(find.widgetWithText(AppFilledButton, '清空'))
          .danger,
      isTrue,
    );
  });
}
