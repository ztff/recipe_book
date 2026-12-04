// 1.9.88 = 补图引导：首页那块色卡上的空位，自己带一枚快门。
//
// 这一版容易写坏的地方不是样式，是**热区**：色卡整块本来就点得开菜谱，
// 里面再长一枚按钮，两边一起响就变成了"点哪里都弹两个东西"。所以这里
// 主要钉三件事：
//   1. 点胶囊只补图、不打开菜谱；点别处只打开菜谱、不补图；
//   2. 长按在色块上仍然弹菜单（没有被新热区吃掉）；
//   3. 形状是描边胶囊、颜色是墨不是焦糖，且长在色块里、大字号不切字。

import 'package:flutter_test/flutter_test.dart';

import 'package:recipe_book/core/design_tokens.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/data/db.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/recipe_card.dart';

RecipeRow _row(int id, String name) {
  return RecipeRow(
    id: id,
    name: name,
    searchKey: name,
    cuisine: '家常',
    taste: '咸鲜',
    difficulty: 1,
    minutes: 20,
    servings: 2,
    tagsText: '',
    cookCount: 0,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );
}

const _inviteKey = ValueKey<String>('placeholder-photo-invite');

Future<void> _pump(
  WidgetTester tester, {
  VoidCallback? onAdd,
  VoidCallback? onTap,
  VoidCallback? onLong,
  double scale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 328,
            child: DishPlaceholderCard(
              recipe: _row(2, '番茄牛腩汤'),
              onTap: onTap ?? () {},
              onLongPress: onLong,
              onAddPhoto: onAdd,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('补图入口', () {
    testWidgets('不传回调时退回 1.9.84 的纯标签形态', (tester) async {
      await _pump(tester);
      expect(find.text('还没拍照片'), findsOneWidget);
      expect(find.text('拍一张'), findsNothing);
      expect(find.byKey(_inviteKey), findsNothing);
    });

    testWidgets('传了回调就是一枚「拍一张」，陈述句不再出现', (tester) async {
      await _pump(tester, onAdd: () {});
      expect(find.text('拍一张'), findsOneWidget);
      expect(find.text('还没拍照片'), findsNothing);
      expect(find.byKey(_inviteKey), findsOneWidget);
    });

    testWidgets('点胶囊只补图，不顺手把菜谱打开', (tester) async {
      var added = 0;
      var opened = 0;
      await _pump(
        tester,
        onAdd: () => added++,
        onTap: () => opened++,
      );
      await tester.tap(find.text('拍一张'));
      await tester.pump();
      expect(added, 1);
      expect(opened, 0, reason: '嵌套热区里，内层必须独占这次点击');
    });

    testWidgets('点色块别处只打开菜谱，不补图', (tester) async {
      var added = 0;
      var opened = 0;
      await _pump(
        tester,
        onAdd: () => added++,
        onTap: () => opened++,
      );
      final cover = tester.getRect(
        find.byKey(const ValueKey<String>('placeholder-cover')),
      );
      // 色块中部偏左：避开右下角的胶囊和右上角的角标
      await tester.tapAt(Offset(cover.left + 60, cover.top + 60));
      await tester.pump();
      expect(opened, 1);
      expect(added, 0);
    });

    testWidgets('色块上长按仍然弹菜单', (tester) async {
      var longed = 0;
      await _pump(tester, onAdd: () {}, onLong: () => longed++);
      final cover = tester.getRect(
        find.byKey(const ValueKey<String>('placeholder-cover')),
      );
      await tester.longPressAt(Offset(cover.left + 60, cover.top + 60));
      await tester.pump();
      expect(longed, 1);
    });
  });

  group('胶囊的形状', () {
    testWidgets('是描边胶囊：1px 墨色描边，不是焦糖、不是实底', (tester) async {
      await _pump(tester, onAdd: () {});
      final scheme = buildTheme(Brightness.dark).colorScheme;
      final box = tester.widget<Container>(
        find
            .descendant(of: find.byKey(_inviteKey), matching: find.byType(Container))
            .first,
      );
      final deco = box.decoration! as BoxDecoration;
      expect(deco.color, isNull, reason: '色卡上不再叠一块实底');
      expect(deco.border, isNotNull);
      final side = (deco.border! as Border).top;
      expect(side.width, 1);
      expect(side.color, scheme.onSurface.withValues(alpha: 0.22));
      expect(
        side.color,
        isNot(scheme.primary),
        reason: '焦糖只留给"要你按的那一个"，这里不是',
      );
    });

    testWidgets('触控目标够高，且完整落在色块里', (tester) async {
      await _pump(tester, onAdd: () {});
      final invite = tester.getRect(find.byKey(_inviteKey));
      final cover = tester.getRect(
        find.byKey(const ValueKey<String>('placeholder-cover')),
      );
      expect(invite.height, greaterThanOrEqualTo(30));
      expect(invite.bottom, lessThanOrEqualTo(cover.bottom - 4));
      expect(invite.left, greaterThanOrEqualTo(cover.left));
      expect(invite.right, lessThanOrEqualTo(cover.right));
    });

    testWidgets('135% 字号下不切字、也不溢出', (tester) async {
      await _pump(tester, onAdd: () {}, scale: 1.35);
      expect(tester.takeException(), isNull);
      final invite = tester.getRect(find.byKey(_inviteKey));
      final text = tester.getRect(find.text('拍一张'));
      // 高度不写死，靠内距自己长：字变大，胶囊跟着变高
      expect(invite.height, greaterThan(33 - 0.5));
      expect(text.top, greaterThanOrEqualTo(invite.top));
      expect(text.bottom, lessThanOrEqualTo(invite.bottom));
      // 字号仍然是 caption（13），不吃到 11.5 那一档
      final style = tester.widget<Text>(find.text('拍一张')).style!;
      expect(style.fontSize, AppType.caption);
    });
  });
}
