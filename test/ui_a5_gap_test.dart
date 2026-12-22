import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 1.9.127 A5：卡片与卡片、卡片与段、卡片与组标题，三层外距各有一个名字。
///
/// A4 收的是"卡里面"，这一批收的是"卡外面"。原先这三层是混着用的：
///
/// - 卡 ↔ 卡：`12` 和 `16` 各占一半（数据页 / 关于页 / 复核页 12，识别页 / 统计页 16）
/// - 卡 → 大段标题：详情页同一页里 `20`（食材、小贴士）和 `32`（步骤、记录）并存，
///   而 1.8.90 的注释早就写了"模块之间统一 32"——20 是漏改
/// - 卡 → 灰色小标签：设置主页 24（`xl` 现算的）、外观页 20（裸的）、谁也没注释
///
/// 口径（`design_tokens.dart` 里各有一段注释）：
/// - `cardGap = 12`：同一段里两张卡挨着
/// - `section = 32`：换一段（大标题之前）
/// - `groupTop = 24`：灰色小标签之前
void main() {
  test('A5 外距：token 值锁', () {
    final src = File('lib/core/design_tokens.dart').readAsStringSync();
    double? valueOf(String name) {
      final m = RegExp('static const double $name = ([\\d.]+);')
          .firstMatch(src);
      return m == null ? null : double.tryParse(m.group(1)!);
    }

    expect(valueOf('cardGap'), 12, reason: '卡与卡');
    expect(valueOf('section'), 32, reason: '段与段');
    expect(valueOf('groupTop'), 24, reason: '组标题之上');
  });

  test('A5 外距：全仓不再有"半档"的裸 20 与裸 32', () {
    final bad = <String>[];
    for (final f
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final src = f.readAsStringSync();
      for (final m in RegExp(
        r'SizedBox\(\s*height:\s*(20|32)\s*\)',
      ).allMatches(src)) {
        final line = src.substring(0, m.start).split('\n').length;
        bad.add(
          '${f.path.split(Platform.pathSeparator).last}:$line  ${m.group(0)}',
        );
      }
    }
    expect(bad, isEmpty, reason: '20 是没人解释过的折中、32 必须写成 AppSpace.section：$bad');
  });

  test('A5 外距：AppCard 后面的第一个 SizedBox 必须走 token', () {
    final bad = <String>[];
    for (final f
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final src = f.readAsStringSync();
      for (final m in RegExp(r'AppCard\(').allMatches(src)) {
        final seg = src.substring(
          m.start,
          (m.start + 200).clamp(0, src.length),
        );
        final hit = RegExp(r'SizedBox\(\s*height:\s*(12|16|20|24)\s*\)')
            .firstMatch(seg);
        if (hit == null) continue;
        final line = src.substring(0, m.start).split('\n').length;
        bad.add(
          '${f.path.split(Platform.pathSeparator).last}:$line  ${hit.group(0)}',
        );
      }
    }
    expect(
      bad,
      isEmpty,
      reason: '卡与卡之间请用 AppSpace.cardGap / section / groupTop：$bad',
    );
  });
}
