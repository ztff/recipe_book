import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/shopping/shopping_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/widgets/swipe_actions.dart';

/// 清单行的左滑删除（1.8.99，方案 B3）：
/// 行高只有 56，原来右边挤着「份量 + 铅笔 + 叉」三样，叉去的正是最容易
/// 误点、又最不需要一直露着的那个。换成左滑之后，行尾只剩铅笔。
Finder _byTip(String message) => find.byWidgetPredicate(
      (w) => w is M3ETooltip && w.message == message,
      description: 'tooltip "$message"',
    );

void main() {
  late AppDb db;
  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
  });
  setUp(() => db.wipeAll());

  Future<void> pumpList(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    db.replaceShopping([
      (name: '猪肋排', qty: 500, unit: '克', group: 0),
      (name: '嫩豆腐', qty: 400, unit: '克', group: 0),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(brightness),
        home: const ShoppingPage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 名字所在的那一行（SwipeActions 整体）。
  Finder rowOf(String name) => find
      .ancestor(of: find.text(name), matching: find.byType(SwipeActions))
      .first;

  /// 行本体的横向位移。
  double offsetOf(WidgetTester tester, String name) {
    final t = tester.widget<Transform>(
      find
          .descendant(
            of: rowOf(name),
            matching: find.byKey(const ValueKey('swipe-foreground')),
          )
          .first,
    );
    return t.transform.getTranslation().x;
  }

  testWidgets('行尾不再有叉，删除只从左滑进', (tester) async {
    await pumpList(tester);
    expect(_byTip('删掉这一项'), findsNothing);
    expect(_byTip('改数量'), findsNWidgets(2), reason: '每行只留铅笔');
  });

  testWidgets('行自带不透明底，深浅两态都跟卡片同一档', (tester) async {
    // 亮色和深色各摆一遍：底色必须等于 cardSurface（卡片 filled 的那一档）。
    // 1.8.99 写死了亮色那档，深色下比卡片暗两级，整张清单成了横条纹。
    for (final b in [Brightness.light, Brightness.dark]) {
      await pumpList(tester, brightness: b);
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(of: rowOf('猪肋排'), matching: find.byType(DecoratedBox))
            .first,
      );
      final color = (box.decoration as BoxDecoration).color;
      expect(
        color,
        cardSurface(buildTheme(b).colorScheme, b),
        reason: '${b.name} 下行底要跟卡片同色，否则会露出深色横带',
      );
    }
  });

  testWidgets('删掉勾过的那行再撤销，勾和已买量一起回来', (tester) async {
    await pumpList(tester);
    final ribs = db.shoppingItems().firstWhere((s) => s.name == '猪肋排');
    db.toggleShopping(ribs.id, true);
    await tester.pumpAndSettle();

    await tester.drag(find.text('猪肋排'), const Offset(-120, 0));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: rowOf('猪肋排'), matching: find.text('删掉')),
    );
    await tester.pumpAndSettle();
    expect(db.shoppingItems().any((s) => s.name == '猪肋排'), isFalse);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    final back = db.shoppingItems().firstWhere((s) => s.name == '猪肋排');
    expect(back.checked, isTrue, reason: '撤销回来还得是「买过了」');
    expect(back.boughtQty, 500, reason: '已买量也要回来，不然会重复买');
  });

  testWidgets('左滑露出「删掉」，点它删掉这一行', (tester) async {
    await pumpList(tester);
    await tester.drag(find.text('猪肋排'), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(offsetOf(tester, '猪肋排'), -76, reason: '动作块宽 76');

    await tester.tap(
      find.descendant(of: rowOf('猪肋排'), matching: find.text('删掉')),
    );
    await tester.pumpAndSettle();

    expect(db.shoppingItems().any((s) => s.name == '猪肋排'), isFalse);
    expect(db.shoppingItems().length, 1, reason: '只删划的那一行');
    expect(find.text('嫩豆腐'), findsOneWidget);
  });

  testWidgets('划得不够一半弹回去，不会误删', (tester) async {
    await pumpList(tester);
    await tester.drag(find.text('猪肋排'), const Offset(-30, 0));
    await tester.pumpAndSettle();
    expect(offsetOf(tester, '猪肋排'), 0);
    expect(db.shoppingItems().length, 2);
  });

  testWidgets('划完手一松不会顺带把那行勾上', (tester) async {
    await pumpList(tester);
    await tester.drag(find.text('猪肋排'), const Offset(-120, 0));
    await tester.pumpAndSettle();
    // 开着的时候点行本体只收起，勾选状态不动。
    // 注意不能点名字：行已经左移 76，名字跑到了屏幕左边看不见的地方，
    // 得点行里还看得见的那一段。
    await tester.tapAt(Offset(320, tester.getCenter(rowOf('猪肋排')).dy));
    await tester.pumpAndSettle();
    expect(offsetOf(tester, '猪肋排'), 0);
    expect(
      db.shoppingItems().firstWhere((s) => s.name == '猪肋排').checked,
      isFalse,
    );
  });
}
