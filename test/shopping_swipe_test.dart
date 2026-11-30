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

  Future<void> pumpList(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    db.replaceShopping([
      (name: '猪肋排', qty: 500, unit: '克', group: 0),
      (name: '嫩豆腐', qty: 400, unit: '克', group: 0),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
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

  testWidgets('行自带不透明底，才不会把底下的动作块透出来', (tester) async {
    await pumpList(tester);
    final box = tester.widget<DecoratedBox>(
      find.descendant(of: rowOf('猪肋排'), matching: find.byType(DecoratedBox)).first,
    );
    final color = (box.decoration as BoxDecoration).color;
    // 1.8.7 起 AppCard 的 filled 默认色就是 surfaceContainerLowest，
    // 行铺同色才看不出拼接（透明的话整行会被 primaryContainer 染成墨块）。
    expect(
      color,
      buildTheme(Brightness.light).colorScheme.surfaceContainerLowest,
    );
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
