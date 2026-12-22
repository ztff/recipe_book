import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

/// 1.9.127 A8 续（第十一批）：M3E 抽屉的用法收成两条硬规则。
///
/// 背景：烹饪模式「看食材」抽屉在 135% 下把最后两行排到屏外（§33）。
/// 复核了全仓 7 处 `M3EBottomSheet.show`，只有这一处出事，原因是它用了
/// `ListView`——ScrollView 在 min-size 的 Column 里会吃满父约束，然后
/// 整块溢出抽屉的可视高度。其余六处用的是 `Column(mainAxisSize.min)`
/// 或 `SingleChildScrollView`（后者按 child 尺寸 constrains，不会撑满）：
///
/// | 弹层 | 内容形态 | 135% 实测 |
/// | --- | --- | --- |
/// | 看食材（烹饪） | ListView | 改前裁掉两行 → 修好（§33） |
/// | 今天吃什么 | SingleChildScrollView | 按钮 2117–2243，未贴底 |
/// | 按标签筛选 | SingleChildScrollView + 0.45 屏上限 | 末行 2222，未贴底 |
/// | 发给附近设备 | Column(min) | 按钮 2022–2148，未贴底 |
/// | 卡片长按菜单 | Column(min) | 末项 2274，未贴底 |
/// | 封面操作 | Column(min) | 把手 1644，末项 2274，未贴底 |
/// | 编辑页输入弹层 | SingleChildScrollView | 内容短 + 键盘顶开 |
///
/// 所以规则不是"给每处补 expanded"，而是：**抽屉里用 ListView 就必须
/// `shrinkWrap`**，否则同一个坑会在下次改动里重现。
void main() {
  List<File> sheetFiles() => Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .where((f) => f.readAsStringSync().contains('M3EBottomSheet.show'))
      .toList();

  test('M3E 抽屉：用了 ListView 就必须 shrinkWrap', () {
    final bad = <String>[];
    for (final f in sheetFiles()) {
      final src = f.readAsStringSync();
      // 只看 show 调用之后的参数块，页面本体自己的长列表不在范围内。
      final at = src.indexOf('M3EBottomSheet.show');
      final body = src.substring(at, math.min(src.length, at + 4000));
      if (body.contains('ListView(') && !body.contains('shrinkWrap: true')) {
        bad.add(f.path);
      }
    }
    expect(
      bad,
      isEmpty,
      reason: 'ListView 在抽屉里会吃满约束并溢出可视高度，'
          '要么 shrinkWrap: true，要么换成 SingleChildScrollView',
    );
  });

  test('M3E 抽屉：两处长内容弹层显式打开到 expanded', () {
    for (final path in <String>[
      'lib/features/cook/cook_mode_page.dart',
      'lib/features/shopping/random_pick_sheet.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(
        src.contains('initialValue: M3EBottomSheetValue.expanded'),
        isTrue,
        reason: '$path 内容会超过半屏，默认 collapsed 会裁掉底部',
      );
    }
  });

  test('M3E 抽屉：全仓调用点数量稳定（7 处）', () {
    // 数字本身不重要，重要的是"新增一处抽屉"时会有人回来看这份清单和上表。
    final n = sheetFiles().length;
    expect(n, 7, reason: '新增/删除抽屉时请同步 docs/ui-issues-ledger.md §34 的复核表');
  });
}
