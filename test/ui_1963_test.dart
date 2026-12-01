import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_chips.dart';

/// 1.9.63：深色下「我选了它」不再是一块白。
///
/// 1.9.61 把选中态统一到墨色，浅色下 `onSurface` 与 M3E chip 用的
/// `secondaryContainer` 恰好同色，所以看不出问题。深色下 `onSurface` 是近白的
/// 米色（#F3EADF），于是底栏指示器、筛选胶囊、编辑页分段控件、分组签一起变成
/// 白底黑字的贴纸——深色页面上最亮的东西恰好是"我选了什么"。
///
/// 现在 `secondaryContainer` 在深色下单独给一档暖灰（浅色不变），
/// [AppPill] 也改成直接取这一支。这里锁三件事：浅色别动、深色别白、字读得清。
void main() {
  Widget host(Widget child, Brightness brightness) => MaterialApp(
    theme: buildTheme(brightness),
    home: Scaffold(body: Center(child: child)),
  );

  Color? pillFill(WidgetTester tester, String label) {
    final box = find.descendant(
      of: find.byWidgetPredicate((w) => w is AppPill && w.label == label),
      matching: find.byType(AnimatedContainer),
    );
    final deco = tester.widget<AnimatedContainer>(box.first).decoration;
    return (deco as BoxDecoration?)?.color;
  }

  double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  testWidgets('深色下选中胶囊是暖灰，不是近白的 onSurface', (tester) async {
    await tester.pumpWidget(
      host(const AppPill(label: '全部', selected: true), Brightness.dark),
    );
    final scheme = buildTheme(Brightness.dark).colorScheme;
    expect(pillFill(tester, '全部'), scheme.secondaryContainer);
    expect(pillFill(tester, '全部'), isNot(scheme.onSurface));
  });

  testWidgets('浅色下选中胶囊还是原来那支墨（1.9.61 不许回退）', (tester) async {
    await tester.pumpWidget(
      host(const AppPill(label: '全部', selected: true), Brightness.light),
    );
    final scheme = buildTheme(Brightness.light).colorScheme;
    expect(pillFill(tester, '全部'), const Color(0xFF241A13));
    expect(pillFill(tester, '全部'), scheme.onSurface);
  });

  test('选中容器两态都立得住，但深色下不能亮到接近文字色', () {
    for (final b in [Brightness.light, Brightness.dark]) {
      final scheme = buildTheme(b).colorScheme;
      // 选中块要能从纸面上分离出来（浅色下是压下去的深块，深色下是浮起来的
      // 浅块，方向相反，但都得看得出边界）。
      expect(
        contrast(scheme.secondaryContainer, scheme.surface),
        greaterThan(1.6),
        reason: '$b 下选中块和纸面糊在一起了',
      );
      // 块上的字得读得清（AA 正文 4.5:1）。
      expect(
        contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
        greaterThan(4.5),
        reason: '$b 下选中块上的字对比度不够',
      );
      if (b == Brightness.dark) {
        // 这条就是 1.9.63 修的那个 bug：深色下 onSurface 是近白，拿它当实底
        // 会变成一块白贴纸。选中块必须离那一档远得多。
        // primaryContainer 一起查：随机挑菜里那个「荤」标、左滑露出层、
        // 编辑页步骤序号都吃它，深色下一白就比「素」「主食」高出一等。
        for (final fillColor in [
          scheme.secondaryContainer,
          scheme.primaryContainer,
        ]) {
          expect(
            fillColor.computeLuminance(),
            lessThan(scheme.onSurface.computeLuminance() * 0.2),
            reason: '深色下强调容器不该亮到接近 onSurface',
          );
        }
      }
    }
  });
}
