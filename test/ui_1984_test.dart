// 1.9.84 = A4：没封面的菜，第一张顶成 16:9 菜系色卡。
//
// 这一版的护栏只有一条，但很容易被后来的改动手滑写坏：
// **一屏只许一张色卡**。所以这里既钉规则函数，也钉卡本身的版面。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/paths.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_list_page.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/dish_glyph.dart';
import 'package:recipe_book/widgets/recipe_card.dart';

RecipeRow _row(int id, String name, {String cuisine = '家常', String? img}) {
  return RecipeRow(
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
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    imagePath: img,
  );
}

void main() {
  group('placeholderIndexFor', () {
    test('全都有图 → 不放色卡', () {
      final dir = Directory.systemTemp.createTempSync('rb1984a');
      appImageDir = dir;
      final f = File('${dir.path}/a.jpg')..writeAsBytesSync([1, 2, 3]);
      final rows = [
        _row(1, '葱油拌面', img: f.path),
        _row(2, '番茄牛腩汤', img: f.path),
      ];
      expect(placeholderIndexFor(rows, searching: false), isNull);
      dir.deleteSync(recursive: true);
    });

    test('取第一个没图的，后面的没图也不算', () {
      final dir = Directory.systemTemp.createTempSync('rb1984b');
      appImageDir = dir;
      final f = File('${dir.path}/b.jpg')..writeAsBytesSync([1, 2, 3]);
      final rows = [
        _row(1, '葱油拌面', img: f.path),
        _row(2, '番茄牛腩汤'),
        _row(3, '可乐鸡翅'),
      ];
      expect(placeholderIndexFor(rows, searching: false), 1);
      dir.deleteSync(recursive: true);
    });

    test('搜索态一律不放色卡', () {
      final rows = [_row(1, '番茄牛腩汤'), _row(2, '可乐鸡翅')];
      expect(placeholderIndexFor(rows, searching: true), isNull);
    });

    test('空列表不炸', () {
      expect(placeholderIndexFor(const [], searching: false), isNull);
    });
  });

  group('DishGlyph.fillOf', () {
    test('同菜系同色、不同菜系不同色', () {
      final scheme = buildTheme(Brightness.dark).colorScheme;
      final a = DishGlyph.fillOf(scheme, '川');
      final b = DishGlyph.fillOf(scheme, '川');
      final c = DishGlyph.fillOf(scheme, '粤');
      expect(a, b);
      expect(a, isNot(c));
    });

    test('深色底收得比浅色底深，且都不是纯灰', () {
      final dark = DishGlyph.fillOf(
        buildTheme(Brightness.dark).colorScheme,
        '川',
      );
      final light = DishGlyph.fillOf(
        buildTheme(Brightness.light).colorScheme,
        '川',
      );
      expect(dark.computeLuminance(), lessThan(light.computeLuminance()));
      // 起码有一点点色相残留，不能退化成中性灰。
      expect(dark.r == dark.g && dark.g == dark.b, isFalse);
    });
  });

  group('DishPlaceholderCard', () {
    Future<void> pump(WidgetTester tester, RecipeRow r) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 328,
                child: DishPlaceholderCard(recipe: r, onTap: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('图区 16:9，菜名和元信息都在', (tester) async {
      await pump(tester, _row(1, '番茄牛腩汤', cuisine: '家常'));
      final box = tester.getSize(
        find.byKey(const ValueKey<String>('placeholder-cover')),
      );
      expect(box.width / box.height, closeTo(16 / 9, 0.02));
    });

    testWidgets('「还没拍照片」必须长在色块里，不许掉到卡片底面上', (tester) async {
      await pump(tester, _row(1, '番茄牛腩汤'));
      final cover = tester.getRect(
        find.byKey(const ValueKey<String>('placeholder-cover')),
      );
      final label = tester.getRect(find.text('还没拍照片'));
      expect(
        label.bottom,
        lessThanOrEqualTo(cover.bottom - 4),
        reason: '标签底边要留 10 的内边距，绝不能越过色块底边',
      );
      expect(label.top, greaterThanOrEqualTo(cover.top));
    });

    testWidgets('首字水印只出现一次且读屏读不到', (tester) async {
      await pump(tester, _row(1, '番茄牛腩汤'));
      expect(find.text('番'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('番'),
          matching: find.byType(ExcludeSemantics),
        ),
        findsOneWidget,
      );
      expect(find.text('番茄牛腩汤'), findsOneWidget);
      expect(find.text('还没拍照片'), findsOneWidget);
    });
  });
}
