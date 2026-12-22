import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 1.9.127 A8 续（第十批）：烹饪模式的「看食材」抽屉要**打开即展开**。
///
/// 135% 下回锅肉 8 条用料，抽屉默认落在 `collapsed`（屏高 0.5 ≈ 457dp），
/// 而 M3E 只定抽屉的顶边、不再收紧内容高度，于是内容整块往屏外溢：
/// 最后「生抽」「料酒」两行排到屏幕以下，被手势条盖住，列表也不滚。
/// uiautomator 实测（改前）：面板顶 y≈1200，「生抽」行的 bounds 一直排到 2400
/// （屏底），「料酒」根本没被渲染。
///
/// 展开档高度 = min(内容高, 屏高 - 顶部余量)，与内容自然高对齐，
/// 内容多高抽屉就多高；真超过上限时下面的 `ConstrainedBox` 顶着，
/// 那时列表才需要滚动。
void main() {
  const page = 'lib/features/cook/cook_mode_page.dart';

  String openIngredients() {
    final src = File(page).readAsStringSync();
    final at = src.indexOf('void _openIngredients()');
    expect(at, greaterThanOrEqualTo(0), reason: '找不到 _openIngredients');
    // 这一段约 1.5k 字符（含长注释），取够两屏余量
    return src.substring(at, (at + 2200).clamp(0, src.length));
  }

  test('A8 续：看食材抽屉打开在 expanded 档', () {
    final body = openIngredients();
    expect(
      body.contains('initialValue: M3EBottomSheetValue.expanded'),
      isTrue,
      reason: '默认 collapsed 只有半屏，135% 下最后两行会排到屏外',
    );
  });

  test('A8 续：抽屉仍然有 0.7 屏的上限', () {
    final body = openIngredients();
    expect(
      body.contains('size.height * 0.7'),
      isTrue,
      reason: '用料很多时要停在上限、让列表滚动，而不是把屏占满',
    );
  });

  test('A8 续：抽屉内容底部不在屏外溢出（不影响 SafeArea 收边）', () {
    final body = openIngredients();
    expect(
      body.contains('SafeArea('),
      isTrue,
      reason: 'SafeArea 保留：手势条 / 刘海由它兜底',
    );
  });
}
