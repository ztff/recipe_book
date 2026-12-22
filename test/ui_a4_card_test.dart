import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 1.9.127 A4：卡片内边只有三档，且 `16` 那一档必须有名字。
///
/// 判据：`AppCard(` 之后出现的第一个 `EdgeInsets` 就是这张卡的内边。
/// 允许的值只有三种，各有说法：
/// - `16`（`AppSpace.card`）：大卡的标准脚垫，全仓 15 处
/// - `24`（`AppSpace.xl`）：只有统计页六格数据卡，格子要塞两行
/// - `12`（`AppSpace.md`）：缩略图小卡（`recipe_card`、`step_crop_review`），图要贴边
///
/// 立这条测试的原因：这 15 处一直是裸 `16`，值对但没有名字——
/// 改一次"卡片呼吸感"要翻 15 个文件。A4 测绘见 `docs/a4-plan.md`。
const _tokens = <String, double>{
  'AppSpace.xs': 4,
  'AppSpace.pair': 6,
  'AppSpace.sm': 8,
  'AppSpace.md': 12,
  'AppSpace.lg': 16,
  'AppSpace.card': 16,
  'AppSpace.page': 20,
  'AppSpace.xl': 24,
  'AppSpace.xxl': 32,
};

String _expand(String s) {
  var out = s;
  _tokens.forEach((name, value) {
    final v = value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toString();
    out = out.replaceAll(name, v);
  });
  return out;
}

/// 取 `EdgeInsets.xxx(...)` 里"横向那一档"的数字：`all(N)` 取 N，
/// `fromLTRB(N,…)` 取第一个，`symmetric(horizontal: N, …)` 取 horizontal。
double? _horizontalOf(String raw) {
  final body = RegExp(r'EdgeInsets\.\w+\(([^)]*)\)').firstMatch(raw)?.group(1);
  if (body == null) return null;
  final flat = _expand(body);
  // 只有 vertical 的 symmetric 不描述横向内边（卡片水平方向交给子组件），跳过
  if (raw.contains('symmetric') && !flat.contains('horizontal')) return null;
  final h = RegExp(r'horizontal:\s*([\d.]+)').firstMatch(flat);
  if (h != null) return double.tryParse(h.group(1)!);
  final first = RegExp(r'([\d.]+)').firstMatch(flat);
  return first == null ? null : double.tryParse(first.group(1)!);
}

void main() {
  test('A4：每张 AppCard 的内边只能取 16 / 24 / 12，且 16 必须走 AppSpace.card', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);

    final unnammed = <String>[];
    final unexpected = <String>[];
    var cardCount = 0;
    var tokenCount = 0;

    for (final f in files) {
      final src = f.readAsStringSync();
      final name = f.path.split(Platform.pathSeparator).last;
      tokenCount += RegExp('AppSpace\\.card').allMatches(src).length;

      for (final m in RegExp(r'AppCard\(').allMatches(src)) {
        cardCount++;
        final seg = src.substring(
          m.start,
          (m.start + 700).clamp(0, src.length),
        );
        final p = RegExp(r'EdgeInsets\.(?:all|fromLTRB|symmetric)\([^)]*\)')
            .firstMatch(seg);
        if (p == null) continue; // 这张卡的内边由子组件自带，不在此测范围
        final raw = p.group(0)!;
        final h = _horizontalOf(raw);
        if (h == null) continue;
        final line =
            '\n  '.length + src.substring(0, m.start).split('\n').length;
        final where = '$name:$line  ${raw.replaceAll('\n', ' ')}';
        if (h == 16 && !raw.contains('AppSpace.card')) {
          unnammed.add(where);
        } else if (h != 16 && h != 24 && h != 12) {
          unexpected.add(where);
        } else if (h == 24 && !name.startsWith('stats_page')) {
          unexpected.add('$where（24 只许统计页用）');
        }
      }
    }

    expect(unnammed, isEmpty, reason: '这些卡还是裸 16，应改成 AppSpace.card：$unnammed');
    expect(unexpected, isEmpty, reason: '这些卡的内边不在三档里：$unexpected');
    // 15 处卡内边 + 统计页注释，至少要覆盖到 12 处
    expect(
      tokenCount,
      greaterThanOrEqualTo(12),
      reason: 'AppSpace.card 用得比预期少：$tokenCount',
    );
    expect(cardCount, greaterThan(20));
  });
}
