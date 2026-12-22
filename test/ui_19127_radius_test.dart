// 1.9.127 · 圆角只认 AppRadius 里的档位。
//
// 这一条盯的不是"当前有没有画错"，而是"下次改 token 时会不会漏掉某处"：
// 写死一个 `circular(14)`，改 AppRadius.card 的时候它不会跟着变，页面上就
// 出现同一语义两种圆角。1.9.127 之前这种写死有 10 处，也都是这么来的。
//
// 两个例外，都已经在源码里写了理由，这里只认这两个数字：
//   4 —— 采购清单那颗 18dp 勾选框的专用值（见 shopping_page 的注释）
//   2 —— 采购进度条（高 4 取半）和裁切角标（10×10 的微圆角）的几何值
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lib 下的 BorderRadius.circular 只允许 token 或两个已登记的例外', () {
    final dartFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));

    final offenders = <String>[];
    final pattern = RegExp(r'BorderRadius\.circular\(([0-9.]+)\)');

    for (final file in dartFiles) {
      final lines = file.readAsStringSync().split('\n');
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        // 注释里提到旧值不算违规（smooth.dart 的说明段就引了一个 16）。
        if (line.trimLeft().startsWith('//')) continue;
        for (final m in pattern.allMatches(line)) {
          final value = m.group(1)!;
          if (value == '4' || value == '2') continue;
          offenders.add('${file.path}:${i + 1}  circular($value)');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: '这些圆角是写死的数字，应改用 AppRadius：\n${offenders.join('\n')}',
    );
  });

  test('AppRadius 的档位各自有语义名', () {
    // 档位总数不是约束，"同屏最多 2 档"才是；但每一档都得说得出用在哪。
    // 这条只防止有人把档位删空或改名后忘了改文档里的引用。
    final tokens = File('lib/core/design_tokens.dart').readAsStringSync();
    for (final name in [
      'small',
      'control',
      'field',
      'card',
      'pill',
      'bar',
    ]) {
      expect(
        tokens.contains('static const double $name'),
        isTrue,
        reason: 'AppRadius.$name 不见了，框架 §4 和调用点都要跟着改',
      );
    }
  });
}
