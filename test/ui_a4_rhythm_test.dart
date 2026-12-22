import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 1.9.127 A4 第二、三组：卡片内部的垂直节奏，和卡内行的左右内边。
///
/// 上一轮（A4 甲）只锁了「卡边到第一行内容」那一圈（`test/ui_a4_card_test.dart`）。
/// 这一轮锁的是**卡里面**：
///
/// - 垂直：相邻两行说的是同一件事（标签 ↔ 它的控件、行 ↔ 它的滑块）用
///   `AppSpace.pair` 6；换一件事用 `AppSpace.md` 12；卡顶/卡底用
///   `AppSpace.cardY` 14。不允许再出现 10 这种"两份各说一半"的数。
/// - 横向：卡内手写的行左右都是 `AppSpace.card` 16，不许左边 12、右边 8。
///
/// 立这条测试的现场：`appearance_settings_page` 那张大卡里七段曾经是
/// 10 / 6 / 12 / 4 / 10 / 4 —— 六种段间距，一条注释都没有；
/// `shopping_page` 那张本单卡里三行手写行是 12/8，而同一张卡下面的清单行
/// 是 `AppListTile`、自带 16 —— 一张卡两种左缘。测绘见 `docs/a4-plan.md`。
void main() {
  test('A4 节奏：token 值锁', () {
    final src = File('lib/core/design_tokens.dart').readAsStringSync();
    double? valueOf(String name) {
      final m = RegExp('static const double $name = ([\\d.]+);')
          .firstMatch(src);
      return m == null ? null : double.tryParse(m.group(1)!);
    }

    expect(valueOf('card'), 16, reason: 'AppSpace.card 不该变（卡内左右）');
    expect(valueOf('cardY'), 14, reason: 'AppSpace.cardY 不该变（卡内上下）');
    expect(valueOf('pair'), 6, reason: 'AppSpace.pair 不该变（段内）');
    expect(valueOf('md'), 12, reason: 'AppSpace.md 不该变（段间）');
  });

  test('A4 节奏：外观页大卡的垂直节奏只有 14 / 6 / 12 / 0 四档', () {
    final src = File('lib/features/settings/appearance_settings_page.dart')
        .readAsStringSync();
    const tokens = <String, double>{
      // 长名在前：`AppSpace.cardY` 必须先于 `AppSpace.card` 替换，
      // 否则会被吃成 "16Y"。
      'AppSpace.cardY': 14,
      'AppSpace.pageBottom': 32,
      'AppSpace.page': 20,
      'AppSpace.card': 16,
      'AppSpace.pair': 6,
      'AppSpace.md': 12,
      'AppSpace.sm': 8,
      'AppSpace.lg': 16,
      'AppSpace.xl': 24,
      'AppSpace.xxl': 32,
    };
    String expand(String s) {
      var out = s;
      tokens.forEach((k, v) {
        out = out.replaceAll(k, v.toStringAsFixed(0));
      });
      return out;
    }

    final bad = <String>[];
    var checked = 0;
    for (final m in RegExp(
      r'EdgeInsets\.fromLTRB\(\s*([^)]*)\)',
    ).allMatches(src)) {
      final flat = expand(m.group(1)!.replaceAll('\n', ' '));
      final nums = RegExp(r'[\d.]+')
          .allMatches(flat)
          .map((e) => double.parse(e.group(0)!))
          .toList();
      if (nums.length != 4) continue;
      // 只查卡内那些（起头是 AppSpace.card）；页级那圈 page 20/8/20/32 不归此测
      if (!m.group(1)!.trimLeft().startsWith('AppSpace.card')) continue;
      checked++;
      final line = src.substring(0, m.start).split('\n').length;
      final top = nums[1];
      final bottom = nums[3];
      final ok =
          const <double>[0, 6, 12, 14].contains(top) &&
          const <double>[0, 6, 12, 14].contains(bottom) &&
          nums[0] == 16 &&
          nums[2] == 16;
      if (!ok) bad.add('appearance_settings_page.dart:$line  $flat');
    }

    // 分段控件那一行是唯一的横向例外（左右 12，控件自带外壳），它不以
    // AppSpace.card 起头，所以天然被跳过；这里再确认它还在，免得被顺手改了。
    expect(
      src.contains('EdgeInsets.fromLTRB(12, 0, 12, AppSpace.md)'),
      isTrue,
      reason: '分段控件的 12 是控件自带外壳，不该被收成 16',
    );
    expect(bad, isEmpty, reason: '这些卡内 fromLTRB 的垂直值不在四档里：$bad');
    expect(checked, greaterThanOrEqualTo(5), reason: '卡内段数比预期少：$checked');
  });

  test('A4 节奏：卡内手写行的左右都是 16，不许 12/8 混写', () {
    final offenders = <String>[];
    for (final path in <String>[
      'lib/features/shopping/shopping_page.dart',
      'lib/features/recipes/recipe_edit_widgets.dart',
    ]) {
      final src = File(path).readAsStringSync();
      final name = path.split('/').last;
      for (final m in RegExp(
        r'EdgeInsets\.fromLTRB\(\s*(\d+)\s*,',
      ).allMatches(src)) {
        final left = int.parse(m.group(1)!);
        if (left == 12) {
          final line = src.substring(0, m.start).split('\n').length;
          offenders.add('$name:$line  左内边还是裸 12');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: '卡内行的左缘要跟卡片内边对齐（AppSpace.card 16）：$offenders',
    );
  });
}
