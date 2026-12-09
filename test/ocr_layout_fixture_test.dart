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
///
/// 1.9.104：口径从「只数条数」加深到「条目骨架」。原来只比 `ingredients`
/// 和 `steps` 的**长度**，用料名从「细面条」变成「面条」、两步被并成一段
/// 但总数恰好没变，这类错法一条都抓不到。现在补两样同样稳的东西：
///   - `ingredientNames` / `ingredientGroups`：每条用料的名字和分组，逐字比。
///     名字是识别层最该稳住的东西，而且改动它一定是 bug。
///   - `stepDigests`：每步「前 10 个字 + 长度档（S/M/L）」。既不会因为多认
///     出一个标点就红，又能抓住「两步合并」「一步被拆」「行首错位」。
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
      'ingredientNames': [for (final i in r.ingredients) i.name],
      'ingredientGroups': [for (final i in r.ingredients) i.group],
      'stepDigests': [for (final s in r.steps) _digest(s.text)],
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
        // 逐字段比要过一道 jsonEncode：`ingredientNames` 这些是 List，
        // 直接 `!=` 比的是引用，永远为真。
        final a = jsonEncode(want[field]);
        final b = jsonEncode(got[field]);
        if (a != b) diffs.add('$k.$field：基线 $a → 现在 $b');
      }
    }
    expect(diffs, isEmpty, reason: diffs.join('\n'));
  });

  // 1.9.105：段落小标题和纯数量词都不许变成一条用料。
  // 这条比基线更硬——基线只保证「跟上次一样」，这条保证「不许是这类词」，
  // 换样本、重建基线都绕不过它。
  test('没有样本把段落标题或纯数量词当成用料', () {
    const junk = {
      '做法',
      '步骤',
      '烹饪步骤',
      '制作步骤',
      '小贴士',
      '提示',
      '备注',
      '用料',
      '食材',
      '食材清单',
      '准备材料',
      '适量',
      '少许',
      '少量',
      '若干',
      '按口味',
      '随意',
    };
    final bad = <String>[];
    for (final e in actual.entries) {
      for (final n in (e.value['ingredientNames'] as List).cast<String>()) {
        if (junk.contains(n.trim())) bad.add('${e.key}：$n');
      }
    }
    expect(bad, isEmpty, reason: '这些行不是用料：\n${bad.join('\n')}');
  });

  // 1.9.107：数量列掉下来的时候不许变成一条用料。
  // 真机反例：B1/B2/B5/B6/B7 那五张，右列的「4片」没人接，
  // 被当成用料名「4片」，再被 `_finalizeIngredient` 把「片」剥成单位，
  // 最后菜谱里多一条叫「4」的用料。
  test('没有样本把纯数量当成用料名', () {
    final numish = RegExp(r'^\d+(\.\d+)?[\u4e00-\u9fa5]{0,2}$');
    final bad = <String>[];
    for (final e in actual.entries) {
      for (final n in (e.value['ingredientNames'] as List).cast<String>()) {
        if (numish.hasMatch(n.trim())) bad.add('${e.key}：$n');
      }
    }
    expect(bad, isEmpty, reason: '这些不是用料名，是数量列：\n${bad.join('\n')}');
  });

  // 1.9.108：数量不许夹在用料名里。
  // 真机反例：A2 `土豆 2个中等大小`、B5 `番茄 ３`、C4 `干辣椒 1个（孩子吃我没放)`。
  // 1.9.110：C3 的 `料酒 1汤勺（1汤勺为` 也收进来了——括号说明被跨行切开，
  // 数字留在名字里。现在括号里的数字说明会被整段截掉，这条不再需要豁免含括号的。
  test('没有样本把数量夹在用料名里', () {
    final headNum = RegExp(r'^[\u4e00-\u9fa5]{2,}\s*[\d０-９]');
    final bad = <String>[];
    for (final e in actual.entries) {
      for (final n in (e.value['ingredientNames'] as List).cast<String>()) {
        final t = n.trim();
        if (headNum.hasMatch(t)) bad.add('${e.key}：$n');
      }
    }
    expect(bad, isEmpty, reason: '数量该在数量栏，不该留在名字里：\n${bad.join('\n')}');
  });

  // 1.9.110：括号说明的尾巴不许单独变成一条用料。
  // C3 每行调料后面都跟着「（1汤勺为15毫升容量的勺)」，被换行切成两行，
  // 后半截 `毫升容量的勺)` 以前会变成一条叫这个名字的用料。
  test('没有样本把括号说明的尾巴当成用料', () {
    final bad = <String>[];
    for (final e in actual.entries) {
      for (final n in (e.value['ingredientNames'] as List).cast<String>()) {
        final t = n.trim();
        if (RegExp(r'[)）]$').hasMatch(t) &&
            !t.contains('（') &&
            !t.contains('(')) {
          bad.add('${e.key}：$n');
        }
      }
    }
    expect(bad, isEmpty, reason: '这些是括号说明的后半截：\n${bad.join('\n')}');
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

  // 1.9.106：菜名不许是界面上顺手捞到的那一行。
  // 三条真机反例：A2 `09:30Q6565`（状态栏）、A3 `步骤4`（章节标题）、
  // A7 `照烧汁（一人份）：2勺生抽|1勺蚝油`（配方行）。
  // 和上面那条用料断言同理，这条绕不过重建基线——改基线也救不回来。
  test('没有样本把状态栏、章节标题、配方行当成菜名', () {
    final bad = <String>[];
    for (final e in actual.entries) {
      final n = (e.value['name'] as String?)?.trim();
      if (n == null || n.isEmpty) continue;
      final why = _whyNotDishName(n);
      if (why != null) bad.add('${e.key}：$n（$why）');
    }
    expect(bad, isEmpty, reason: '这些不是菜名：\n${bad.join('\n')}');
  });
}

/// 返回非 null 表示这行不像菜名，值是原因。
String? _whyNotDishName(String t) {
  if (RegExp(r'^\d{1,2}\s*[:：]\s*\d{2}').hasMatch(t)) return '状态栏时钟';
  final hasCn = RegExp(r'[\u4e00-\u9fa5]').hasMatch(t);
  if (!hasCn && t.length <= 8) return '没有中文的短串';
  for (final h in const ['步骤', '用料', '食材', '做法', '小贴士', '提示', '备注']) {
    if (t.startsWith(h)) return '章节标题';
  }
  if (t.contains('|')) return '配方/表格行';
  return null;
}

/// 一步正文的「骨架」：前 10 个字 + 长度档。
///
/// 只取前 10 字是为了扛住识别层的小改动（多一个标点、少一个空格不该红）；
/// 长度用 S/M/L 三档而不是精确值，同理。但「两步并成一 步」「一步被拆成
/// 两段」「行首被别的内容顶掉」这三种真错法，一定会改到这里。
String _digest(String text) {
  final t = text.replaceAll(RegExp(r'\s+'), '');
  final head = t.length <= 10 ? t : t.substring(0, 10);
  final band = t.length < 25 ? 'S' : (t.length <= 60 ? 'M' : 'L');
  return head + '#' + band;
}

OcrLayout _loadLayout(File f) {  final map = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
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
