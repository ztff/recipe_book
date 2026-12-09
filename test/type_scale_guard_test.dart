import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/design_tokens.dart';

/// 1.9.103：字阶不许散落在各页里。
///
/// 之前审查扫出 5 处字面量 `fontSize`，其中三处是「当时手写一个数觉得刚好」，
/// 后面再调字阶就会漏掉它们。这条测试把规则固定下来：`lib/` 里除了明列的
/// 装饰性字号，一律走 [AppType] 的档位。
void main() {
  /// 允许的字面量：文件名 → 允许的值 + 理由。
  /// 首字水印不是文字信息，是一块随封面走的纹理，不参与字阶。
  const allowed = <String, List<int>>{
    'lib/widgets/recipe_card.dart': [96],
  };

  test('lib/ 下不再有散落的字面量 fontSize', () {
    final offenders = <String>[];
    final pattern = RegExp(r'fontSize:\s*(\d+(?:\.\d+)?)');

    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final rel = f.path.replaceAll(r'\', '/');
      final ok = allowed[rel] ?? const <int>[];
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        for (final m in pattern.allMatches(line)) {
          final v = double.parse(m.group(1)!);
          if (ok.contains(v)) continue;
          offenders.add('$rel:${i + 1}  fontSize: $v');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: '这些地方该用 AppType 的档位，或在 design_tokens 里补一档：\n'
          '${offenders.join('\n')}',
    );
  });

  test('字阶档位按大小排好，没有重复值', () {
    final scale = [
      AppType.label,
      AppType.caption,
      AppType.body,
      AppType.cardTitle,
      AppType.timer,
      AppType.title,
      AppType.display,
    ];
    for (var i = 1; i < scale.length; i++) {
      expect(
        scale[i],
        greaterThan(scale[i - 1]),
        reason: '字阶必须严格递增：${scale[i - 1]} → ${scale[i]}',
      );
    }
  });
}
