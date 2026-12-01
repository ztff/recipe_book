import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_chips.dart';

/// 1.9.61：「我选了它」全局只有一种颜色。
///
/// 改之前首页菜系「全部」是焦糖实底（`scheme.primary`），选菜页的份量/排序
/// 胶囊、编辑页的分段控件选中都是墨色（M3E chip 的 `secondaryContainer`）。
/// 同一个意思两种颜色，橙色还被零散的文字动作摊薄。现在选中一律墨色，
/// 焦糖只留给"要你按的那一个"。
void main() {
  Widget host(Widget child) => MaterialApp(
    theme: buildTheme(Brightness.light),
    home: Scaffold(body: Center(child: child)),
  );

  Color? pillFill(WidgetTester tester, String label) {
    final box = find.descendant(
      of: find.byWidgetPredicate(
        (w) => w is AppPill && w.label == label,
      ),
      matching: find.byType(AnimatedContainer),
    );
    final deco = tester.widget<AnimatedContainer>(box.first).decoration;
    return (deco as BoxDecoration?)?.color;
  }

  testWidgets('选中是墨色，不是焦糖', (tester) async {
    await tester.pumpWidget(host(const AppPill(label: '全部', selected: true)));
    final scheme = buildTheme(Brightness.light).colorScheme;
    expect(pillFill(tester, '全部'), scheme.onSurface);
    expect(pillFill(tester, '全部'), isNot(scheme.primary));
  });

  testWidgets('未选中是透明，只有字', (tester) async {
    await tester.pumpWidget(host(const AppPill(label: '川菜')));
    expect(pillFill(tester, '川菜'), const Color(0x00000000));
  });

  testWidgets('点一下换选中：底色跟着走', (tester) async {
    var picked = '全部';
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => host(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final c in ['全部', '川菜'])
                AppPill(
                  label: c,
                  selected: picked == c,
                  onTap: () => setState(() => picked = c),
                ),
            ],
          ),
        ),
      ),
    );

    expect(pillFill(tester, '全部'), isNot(const Color(0x00000000)));
    await tester.tap(find.text('川菜'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));

    expect(pillFill(tester, '川菜'), isNot(const Color(0x00000000)));
    expect(pillFill(tester, '全部'), const Color(0x00000000));
  });

  test('两种控件同色的前提：M3E chip 的选中底和 onSurface 是同一支墨', () {
    for (final b in [Brightness.light, Brightness.dark]) {
      final scheme = buildTheme(b).colorScheme;
      // AppPill 用 onSurface，M3E chip 用 secondaryContainer——这支色板里
      // 两者必须是同一个值，否则"统一"只是口头上的。
      expect(scheme.secondaryContainer, scheme.onSurface);
    }
  });
}
