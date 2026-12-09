import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:recipe_book/core/ocr.dart';
import 'package:recipe_book/core/screenshot_parser.dart';

/// 真机识别留档 → 结构回归网（1.9.98）
///
/// 这套 fixture 是**真机跑出来的原始行**，不是手写的理想数据：
/// 每一份都是 App 在 `OcrRawStore` 里存下的 `OcrLayout` 快照，字段与生产一致
/// （text / left / top / right / bottom / score / tile / alt）。
///
/// 为什么需要：
///   1. 15 张压测样本的解析结果此前只有 REPORT 里的一句话，改一行正则就可能悄悄变差；
///   2. Kotlin 侧（切行、det 框边界）没有任何测试，只能靠它当镜子；
///   3. 将来改识别层后，跑一遍就知道哪几张变好、哪几张变坏。
///
/// 怎么加样本：
///   `pwsh -File tool/ocr-stress.ps1 -OutDir <dir>` → `adb pull .../files/ocr_raw`
///   → `tool/build-ocr-fixtures.ps1` 归档成 `test/fixtures/ocr/<样本名>.json`
///   → `flutter test test/ocr_layout_fixture_test.dart --dart-define=UPDATE_BASELINE=true`
///
/// 断言口径刻意选「稳的」：菜名、用料条数、步骤条数、是否退化、小贴士有无。
/// 正文逐字比对不放进基线 —— 识别层一动就会全红，反而没人看。
void main() {
  const update = bool.fromEnvironment('UPDATE_BASELINE');
  final dir = Directory(p.join('test', 'fixtures', 'ocr'));
  final baselineFile = File(p.join(dir.path, 'baseline.json'));

  final files = dir.existsSync()
      ? (dir
            .listSync()
            .whereType<File>()
            .where((f) => p.extension(f.path) == '.json')
            .where((f) => p.basename(f.path) != 'baseline.json')
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];

  test('fixture 目录里有样本', () {
    expect(
      files.length,
      greaterThanOrEqualTo(10),
      reason: 'test/fixtures/ocr 下应至少有 10 份真机留档',
    );
  });

  final actual = <String, Map<String, Object?>>{};
  for (final f in files) {
    final key = p.basenameWithoutExtension(f.path);
    final layout = _loadLayout(f);
    final r = parseScreenRecipe(layout);
    actual[key] = {
      'name': r.name,
      'ingredients': r.ingredients.length,
      'steps': r.steps.length,
      'fallback': r.stepsFallback,
      'tips': r.tips != null,
      'lines': layout.lines.length,
    };
  }

  if (update) {
    final body = const JsonEncoder.withIndent('  ').convert(actual);
    baselineFile.writeAsStringSync(body + '\n');
    // ignore: avoid_print
    print('已写入基线：${baselineFile.path}（${actual.length} 张）');
    return;
  }

  test('基线与当前解析一致', () {
    expect(
      baselineFile.existsSync(),
      isTrue,
      reason: '缺 baseline.json，先跑 --dart-define=UPDATE_BASELINE=true 生成',
    );
    final base =
        jsonDecode(baselineFile.readAsStringSync()) as Map<String, dynamic>;
    final keys = {...base.keys, ...actual.keys}..toList();
    final diffs = <String>[];
    for (final k in keys) {
      final want = base[k] as Map<String, dynamic>?;
      final got = actual[k];
      if (want == null) {
        diffs.add('$k：基线里没有（新增样本，需更新基线）');
        continue;
      }
      if (got == null) {
        diffs.add('$k：样本文件不见了（基线有，fixture 没有）');
        continue;
      }
      for (final field in want.keys) {
        final a = want[field];
        final b = got[field];
        if (a != b) diffs.add('$k.$field：基线 $a → 现在 $b');
      }
    }
    expect(diffs, isEmpty, reason: diffs.join('\n'));
  });

  // 这一条单独钉住「det 侧吞掉行首编号」的现状。
  // A5 回锅肉那张：8 条编号在原始行里只剩 4 个（1、3、5、6、8 五个，其中 8 有），
  // 2/4/7 的数字压根没进 OcrLayout。哪天 Kotlin 侧修好了，这里会红，提醒更新基线。
  test('已知缺陷：回锅肉那张的行首编号缺失', () {
    final f = files.where((e) => p.basename(e.path).contains('A5')).firstOrNull;
    if (f == null) {
      // ignore: avoid_print
      print('没有 A5 fixture，跳过（样本集合不全）');
      return;
    }
    final layout = _loadLayout(f);
    final body = layout.lines
        .map((e) => e.text.trim())
        .where((t) => t.length > 12)
        .toList();
    final headless = body
        .where(
          (t) =>
              !RegExp(r'^(步骤|第)?\s*\d{1,2}\s*[、.．,，)）]').hasMatch(t) &&
              !RegExp(r'^[①②③④⑤⑥⑦⑧⑨⑩]').hasMatch(t) &&
              !t.startsWith('(') &&
              !t.startsWith('（'),
        )
        .length;
    // 现在的真机输出里，长正文中有 3 行是没有编号的（编号被吃掉的那几条）
    expect(
      headless,
      greaterThanOrEqualTo(3),
      reason: '编号缺失的现状变了：现在 $headless 行无编号，说明识别层有变化，重新核对基线',
    );
  });
}

OcrLayout _loadLayout(File f) {
  final map = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
  OcrLine line(Map<String, dynamic> m) => OcrLine(
    text: (m['text'] ?? '') as String,
    top: (m['top'] as num).toDouble(),
    bottom: (m['bottom'] as num).toDouble(),
    left: (m['left'] as num).toDouble(),
    right: (m['right'] as num).toDouble(),
    score: (m['score'] as num?)?.toDouble(),
    tile: (m['tile'] as num?)?.toInt() ?? -1,
    alt: m['alt'] as String?,
  );
  return OcrLayout(
    lines: [
      for (final e in (map['lines'] as List))
        line(e as Map<String, dynamic>),
    ],
    width: (map['width'] as num).toInt(),
    height: (map['height'] as num).toInt(),
    downscaled: map['downscaled'] == true,
    droppedLines: [
      for (final e in ((map['droppedLines'] as List?) ?? const []))
        line(e as Map<String, dynamic>),
    ],
  );
}
