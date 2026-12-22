import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/data/seed.dart';

/// 1.9.127 A8 续：九道菜用料体检（这一版把它固化成可重复跑的测试）。
///
/// 起因是回锅肉那道菜食材是空的。查下来是那张截图本来就没有食材段，
/// 顺手把 8 道示例菜也过了一遍：结构上全干净，没有一条要改。
///
/// 这里把「干净」的定义写下来，以后往 seed 里加菜也走这几条：
///
/// 1. 每道菜至少一条用料（不然详情页又会出现「食材 0 种」）
/// 2. 每条都要么「有数字 + 有单位」，要么「单位是适量/少许且没有数字」
///    —— 有单位没数字（「克」）、有数字没单位（「200」）都不算写完
/// 3. 分组只有主料/辅料/调料三档
/// 4. 同一道菜里不许出现两条同名的（采购清单会并成一条，量却算两遍）
/// 5. 数量必须 > 0（0 克和负数没有任何意义）
/// 6. 每道菜至少有一条主料（全是调料的不叫菜）
void main() {
  const vague = {'适量', '少许'};
  const groups = {'主料', '辅料', '调料'};

  final drafts = seedDrafts();

  test('seed 有 8 道菜，名字不重复', () {
    expect(drafts.length, 8);
    final names = drafts.map((d) => d.name).toList();
    expect(names.toSet().length, names.length);
  });

  for (final d in drafts) {
    test('${d.name}：用料结构完整', () {
      expect(d.ingredients, isNotEmpty, reason: '没有用料会显示「食材 0 种」');

      for (final i in d.ingredients) {
        expect(i.name.trim(), isNotEmpty, reason: '空名行');
        final unit = (i.unit ?? '').trim();
        final q = i.qty;

        if (vague.contains(unit)) {
          expect(q, isNull, reason: '「$unit」不该再带数字 ${i.name}');
        } else {
          expect(q, isNotNull, reason: '${i.name} 缺数量（单位写的是「$unit」）');
          expect(unit, isNotEmpty, reason: '${i.name} 有数量没单位');
          expect(q! > 0, isTrue, reason: '${i.name} 的数量要大于 0');
        }

        expect(groups.contains(i.grp), isTrue,
            reason: '${i.name} 的分组「${i.grp}」不在三档里');
      }

      final names = d.ingredients.map((i) => i.name.trim()).toList();
      expect(names.toSet().length, names.length, reason: '同一道菜里用料重名');

      expect(
        d.ingredients.any((i) => i.grp == '主料'),
        isTrue,
        reason: '一道菜至少得有一条主料',
      );
    });
  }
}
