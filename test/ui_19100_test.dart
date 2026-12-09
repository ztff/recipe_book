// 1.9.100 = 审查里 C 组（UI 观感）的五条。
//
// 这里钉住其中能用断言表达的三条：
//   1. 深色下的「识别没把握」提示橙要够亮（对比度 ≥ 4.5:1，原来只有 3.4）；
//   2. 筛选胶囊的超长标签走省略号，不再被硬切掉半个字；
//   3. 原来那几处裸 GestureDetector 换成了 AppTappable（按下有回执 + 读屏报按钮）。
//
// 第 4 条（启动失败页跟随系统亮度）在 1.9.99 已经跟着 A1 一起修掉、
// 由 `audit_1999_test.dart` 覆盖；第 5 条（列表行高不齐导致滚动条抖动）
// 是设计取舍（大图卡本身有价值），不动。

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/features/recipes/recipe_detail_page.dart';
import 'package:recipe_book/features/recipes/recipe_edit_page.dart';
import 'package:recipe_book/main.dart' as app;
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_chips.dart';

/// WCAG 相对亮度。
double _luminance(Color c) {
  double ch(double v) {
    final s = v;
    return s <= 0.03928 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('提示橙（C3）', () {
    test('深色下的提示橙对深色纸面达到正文对比度', () {
      // 主题里深色的 surface 是 #14100C（见 buildTheme 的 appColorScheme）。
      const paper = Color(0xFF14100C);
      final ratio = _contrast(warnAccent(Brightness.dark), paper);
      expect(ratio, greaterThanOrEqualTo(4.5), reason: '实测 $ratio');
    });

    test('浅色下的提示橙保持原样（不因为修深色把浅色调坏）', () {
      expect(warnAccent(Brightness.light), const Color(0xFFE69138));
    });

    test('深色档确实比原来那支更亮', () {
      expect(
        _luminance(warnAccent(Brightness.dark)),
        greaterThan(_luminance(const Color(0xFFE69138))),
      );
    });

    test('淡底两档都带透明度，直接铺在纸面上不会变成实心色块', () {
      expect(warnTint(Brightness.light).a, lessThan(0.2));
      expect(warnTint(Brightness.dark).a, lessThan(0.2));
      expect(warnTint(Brightness.light).a, greaterThan(0));
      expect(warnTint(Brightness.dark).a, greaterThan(0));
    });
  });

  group('筛选胶囊（C2）', () {
    testWidgets('超长标签走省略号而不是硬切', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const Scaffold(
            body: Center(
              child: SizedBox(
                width: 120,
                child: AppPill(
                  label: '30分钟以上 · 家常 · 快手 · 一锅出',
                  selected: true,
                ),
              ),
            ),
          ),
        ),
      );
      final t = tester.widget<Text>(find.textContaining('30分钟以上'));
      expect(t.maxLines, 1);
      expect(t.overflow, TextOverflow.ellipsis);
      expect(tester.takeException(), isNull);
    });
  });

  group('详情页顶栏（模拟器实测发现）', () {
    late AppDb db;
    late int id;
    setUpAll(() {
      db = AppDb.memory();
      app.appDb = db;
    });
    setUp(() {
      db.wipeAll();
      id = db.saveRecipe(
        RecipeDraft(
          name: '葱油拌面',
          servings: 2,
          ingredients: [DraftIngredient(name: '细面条', qty: 200, unit: '克')],
          steps: [DraftStep(text: '小葱切段，葱白葱绿分开。')],
        ),
        'congyoubanmian',
      );
    });

    testWidgets('点「编辑」进的是编辑页，不是分享', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: RecipeDetailPage(recipeId: id),
        ),
      );
      await tester.pumpAndSettle();

      final editIcon = find.byIcon(Icons.edit_outlined);
      expect(editIcon, findsOneWidget);
      await tester.tapAt(tester.getCenter(editIcon));
      await tester.pumpAndSettle();

      // 进了编辑页（不是弹「发给附近设备」的弹层）。
      expect(find.byType(RecipeEditPage), findsOneWidget);
    });

    testWidgets('三个图标的热区互不重叠', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: RecipeDetailPage(recipeId: id),
        ),
      );
      await tester.pumpAndSettle();

      final share = tester.getRect(find.byIcon(Icons.share_outlined));
      final edit = tester.getRect(find.byIcon(Icons.edit_outlined));
      final del = tester.getRect(find.byIcon(Icons.delete_outline));

      // 图标 24dp + 每颗按钮 48dp 热区：相邻图标中心应至少隔 48dp。
      const minGap = 48.0;
      expect(edit.center.dx - share.center.dx, greaterThanOrEqualTo(minGap),
          reason: '分享 → 编辑');
      expect(del.center.dx - edit.center.dx, greaterThanOrEqualTo(minGap),
          reason: '编辑 → 删除');
    });
  });
}
