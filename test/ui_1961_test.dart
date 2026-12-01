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

  test('浅色下两种选中是同色的前提：chip 的底就是 onSurface 那支墨', () {
    // 只断言浅色。1.9.63 之前这条对明暗都成立；深色巡检发现 onSurface
    // 在深色是近白，拿它当实底会变成白块，于是深色下单独给了一档暖灰。
    // 深色那支的不变量在 ui_1963_test.dart。
    final scheme = buildTheme(Brightness.light).colorScheme;
    // AppPill 用 secondaryContainer，M3E chip 用的也是——这支色板里浅色下
    // 两者必须都是墨，否则"统一"只是口头上的。
    expect(scheme.secondaryContainer, scheme.onSurface);
    expect(scheme.secondaryContainer, const Color(0xFF241A13));
  });
}
