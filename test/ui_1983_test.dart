import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/data/image_store.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/dish_glyph.dart';
import 'package:recipe_book/widgets/recipe_card.dart';

/// 1.9.83：没封面的菜在行首长了一枚菜系色章。
///
/// 三条要守住的事：
/// 1. 没封面的行**确实**有这一枚，且是 40×40 的方章（不跟字号缩放）；
/// 2. 同菜系同色——颜色只由菜系决定，不看时间、不看封面、不随机；
/// 3. 有封面的行**不出现**它：那张照片本身就是这一行的色点。
void main() {
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );

  setUp(() => appImageDir = Directory.systemTemp.createTempSync('ui1983_'));

  RecipeRow dish({
    int id = 1,
    String name = '番茄牛腩汤',
    String cuisine = '家常',
    String? imagePath,
  }) => RecipeRow(
    id: id,
    name: name,
    searchKey: name,
    cuisine: cuisine,
    taste: '咸鲜',
    difficulty: 1,
    minutes: 20,
    servings: 2,
    tagsText: '',
    cookCount: 0,
    createdAt: DateTime(2026, 12, 1),
    updatedAt: DateTime(2026, 12, 1),
    imagePath: imagePath,
  );

  Future<void> pumpRows(WidgetTester tester, List<RecipeRow> rows) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: Column(
            children: [
              for (final r in rows)
                RecipeListRow(recipe: r, onTap: () {}, showCookChip: false),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  }

  Color glyphColor(WidgetTester tester, int index) {
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(DishGlyph).at(index),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    return (box.decoration as BoxDecoration).color!;
  }

  testWidgets('没封面的行：行首有一枚 40 的色章', (tester) async {
    await pumpRows(tester, [dish()]);

    expect(find.byType(RecipeListRow), findsOneWidget);
    expect(find.byType(DishGlyph), findsOneWidget);

    final size = tester.getSize(find.byType(DishGlyph));
    expect(size.width, DishGlyph.size);
    expect(size.height, DishGlyph.size);
    expect(DishGlyph.size, 40);

    // 首字取菜名第一个字，不是「菜」也不是空白
    expect(find.text('番'), findsOneWidget);
  });

  test('同菜系同色，不同菜系不同色', () {
    // 颜色由色相推出，色相写死在表里：同菜系必须同值
    expect(DishGlyph.hueOf('川菜'), DishGlyph.hueOf('川菜'));
    expect(DishGlyph.hueOf('粤菜'), isNot(DishGlyph.hueOf('川菜')));
    expect(DishGlyph.hueOf('江浙'), isNot(DishGlyph.hueOf('湘菜')));
    // 空菜系 / 没见过的菜系落到同一个中性档，不会凭空多出第七种颜色
    expect(DishGlyph.hueOf(''), DishGlyph.hueOf('东南亚'));
  });

  testWidgets('两行都是川菜：两枚色章一个颜色', (tester) async {
    await pumpRows(tester, [
      dish(id: 1, name: '水煮肉片', cuisine: '川菜'),
      dish(id: 2, name: '回锅肉', cuisine: '川菜'),
    ]);

    expect(find.byType(DishGlyph), findsNWidgets(2));
    expect(glyphColor(tester, 0), glyphColor(tester, 1));
  });

  testWidgets('有可读封面的行：不出现色章', (tester) async {
    imageFile('ui1983_cover.png').writeAsBytesSync(png);
    await pumpRows(tester, [
      dish(id: 1, name: '葱油拌面', cuisine: '江浙', imagePath: 'ui1983_cover.png'),
    ]);

    expect(find.byType(RecipeListRow), findsOneWidget);
    expect(find.byType(DishGlyph), findsNothing);
  });
}
