import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'support/test_cover.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/core/app_settings.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/main.dart' as app;

/// 1.9.60：没封面的详情页，一屏里不写两遍菜名。
///
/// 没图时顶栏展开态就是一条 56 的实底栏，紧贴着下面的大标题，同一个名字
/// 上下挨着出现两次（135% 字号下更扎眼）。现在顶栏标题等正文那个大标题
/// 滚出去了再淡进来：首屏只有一处名字，往下滑名字也不会丢。
void main() {
  late AppDb db;

  setUpAll(() {
    db = AppDb.memory();
    app.appDb = db;
    appImageDir = Directory.systemTemp.createTempSync('ui1960_');
  });
  setUp(() {
    db.wipeAll();
    appSettings.value = const AppSettings(defaultSort: 'name');
  });
  tearDownAll(() {
    appSettings.value = const AppSettings();
  });

  RecipeRow add(String name, {String? cover}) {
    final id = db.saveRecipe(
      RecipeDraft(
        name: name,
        ingredients: [DraftIngredient(name: '盐')],
        // 步骤写长一点，页面才有得滚——不然内容不足一屏，滑动无从发生。
        steps: [
          for (var i = 1; i <= 12; i++)
            DraftStep(text: '第 ' + i.toString() + ' 步：慢慢炖，别急。'),
        ],
        imagePath: cover == null ? null : writeTestCover(cover),
      ),
      '',
    );
    return db.queryRecipes().firstWhere((r) => r.id == id);
  }

  Future<void> open(WidgetTester tester, int id) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: RecipeDetailPage(recipeId: id)));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('没封面、刚打开：顶栏没有名字，正文只写一遍', (tester) async {
    final r = add('番茄牛腩汤');
    await open(tester, r.id);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('detail-bar-title')), findsNothing);
    expect(find.text('番茄牛腩汤'), findsOneWidget);
  });

  testWidgets('没封面、往下滑：顶栏把菜名补回来', (tester) async {
    final r = add('番茄牛腩汤');
    await open(tester, r.id);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -220));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('detail-bar-title')), findsOneWidget);
  });

  testWidgets('有封面、刚打开：顶栏没有名字，图上只写一遍', (tester) async {
    final r = add('葱油拌面', cover: 'a.png');
    await open(tester, r.id);

    expect(tester.takeException(), isNull);
    // 1.9.127：照片态也不再常显。1.9.60 时它常显是因为标题读得完整；
    // 135% 下顶栏只剩约五个字的位置，切出来的是残句，而正文大标题
    // 就在它下面 8dp。三态现在并成一条规则：一屏只留一处名字。
    expect(find.byKey(const ValueKey('detail-bar-title')), findsNothing);
    expect(find.text('葱油拌面'), findsOneWidget);
  });

  testWidgets('有封面、往下滑：顶栏把菜名补回来', (tester) async {
    final r = add('葱油拌面', cover: 'a.png');
    await open(tester, r.id);

    // 头图占掉 cover 那么高，阈值跟着下移，所以这里要滑得比无图态更远。
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -420));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('detail-bar-title')), findsOneWidget);
  });

  testWidgets('一屏字号拉大也不溢出', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final r = add('小时候外婆做的那种番茄牛腩汤');
    await open(tester, r.id);

    expect(tester.takeException(), isNull);
    expect(find.text('小时候外婆做的那种番茄牛腩汤'), findsOneWidget);
  });
}
