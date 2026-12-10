// U03 收尾（1.9.125）：全站胶囊左右内边距 16 → 12。
//
// 测绘在 `docs/ui-review-1.9.md` §78。要点：识别规则页那五枚在 135% 下
// 内容 369dp，加左右各 20 是 409 对屏宽 411 —— 右端 20dp 边距一点不剩，
// 最后一枚贴死在屏幕右缘，再盖 56 宽渐隐带，读起来就是"被切了"。
//
// 收内边距是唯一对每一枚都生效的杠杆（五枚一起省 40dp，内容落到 329）；
// 只收间距省 16、只改文案省 19，都不够。
//
// 这篇守两件事：主题里真的收到了 12；五枚 + 两侧 20 真的能放进 411dp。

import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:recipe_book/core/theme.dart';
import 'package:recipe_book/platform/material_bridge.dart';
import 'package:recipe_book/widgets/app_chips.dart';

void main() {
  test('主题把胶囊内边距收到 12，vendor 默认仍是 16', () {
    final chip = buildExpressiveTheme(Brightness.dark).chipTheme;
    expect(chip.labelStartPadding, 12, reason: '左侧内边距（U03 收尾）');
    expect(chip.endPadding, 12, reason: '右侧内边距（U03 收尾）');
    // 高度不动：收的只是横向，32 高是这套胶囊的身份。
    expect(chip.height, 32);
    // 只覆盖了两个值，vendor 的默认值不该被顺手改掉。
    expect(M3EChipTheme.defaults.labelStartPadding, 16);
  });

  testWidgets('五枚筛选胶囊 + 两侧 20 边距能放进 411dp', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    const filters = ['全部', '主料', '辅料', '调料', '自定义'];
    final keys = [for (var i = 0; i < filters.length; i++) GlobalKey()];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: M3ETheme(
          data: buildExpressiveTheme(Brightness.dark),
          child: Scaffold(
            body: Builder(
              builder: (ctx) => MediaQuery(
                // 真机是「App 130% × 系统 135%」，合成后取 1.35（见
                // effectiveTextScale）。这里直接给最终值。
                data: MediaQuery.of(ctx)
                    .copyWith(textScaler: const TextScaler.linear(1.35)),
                child: Row(
                  children: [
                    for (var i = 0; i < filters.length; i++)
                      Padding(
                        key: keys[i],
                        padding: const EdgeInsets.only(right: 8),
                        child: AppChoiceChip(
                          label: Text(filters[i]),
                          selected: i == 0,
                          onSelected: (_) {},
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    var total = 0.0;
    for (var i = 0; i < filters.length; i++) {
      total += tester.getSize(find.byKey(keys[i])).width;
    }

    // 屏宽 411（1080 / 2.625），页面左右各 20 → 可用 371。
    expect(
      total,
      lessThanOrEqualTo(371),
      reason:
          '1.9.125 之前是 409（右端 20 边距被吃光，最后一枚贴屏），'
          '收到 12 之后应落在 330 上下',
    );
    // 同时不能收过头：五个太小会显得抠门，给个下界防手滑。
    expect(total, greaterThan(280));
  });
}
