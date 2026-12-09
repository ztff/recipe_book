part of 'screenshot_parser.dart';

/// 识别出来的散行先「整形」：括号没闭合的续行合回去、同一行左右两栏的碎片拼回一行。
///
/// 分库就没法调下面的私有函数了，所以用 `part`；这一段的输入输出都是 [OcrLine]，
/// 和业务没关系，是纯文本处理，单独放一个文件读起来最省事。

/// 括号没闭合的续行（「1个（孩子吃我没」+「放)」）合回上一行。
List<OcrLine> _joinContinuation(List<OcrLine> lines) {
  final out = <OcrLine>[];
  final open = RegExp(r'[（(]');
  final close = RegExp(r'[）)]');
  for (final line in lines) {
    final t = line.text.trim();
    final prev = out.isEmpty ? null : out.last;
    final tailLike = t.length <= 4 && close.hasMatch(t);
    if (tailLike && prev != null) {
      final opens = open.allMatches(prev.text).length;
      final closes = close.allMatches(prev.text).length;
      if (opens > closes) {
        out.removeLast();
        final conf = _mergedConfidence([prev, line]);
        out.add(OcrLine(
          text: prev.text + t,
          top: prev.top,
          bottom: line.bottom,
          left: prev.left,
          right: line.right,
          score: conf.score,
          minScore: conf.minScore,
          tile: prev.tile >= 0 ? prev.tile : line.tile,
          alt: conf.alt,
        ));
        continue;
      }
    }
    out.add(line);
  }
  return out;
}

/// PaddleOCR 会把同一行的「名称」和「数量」拆成两个框分别返回，
/// ML Kit 则合成一行。这里按纵向重叠把碎片合回去，解析逻辑才不用改两套。
List<OcrLine> _mergeRowFragments(List<OcrLine> lines) {
  if (lines.isEmpty) return lines;
  final sorted = [...lines]..sort((a, b) => a.top.compareTo(b.top));
  final rows = <List<OcrLine>>[];
  for (final line in sorted) {
    final h = (line.bottom - line.top).clamp(1.0, 1e6);
    var placed = false;
    for (final row in rows) {
      final ref = row.first;
      final refH = (ref.bottom - ref.top).clamp(1.0, 1e6);
      final overlap =
          math.min(line.bottom, ref.bottom) - math.max(line.top, ref.top);
      if (overlap > math.min(h, refH) * 0.6) {
        row.add(line);
        placed = true;
        break;
      }
    }
    if (!placed) rows.add([line]);
  }

  const numberish = r'^[\d半一二两三四五六七八九十]+';
  final out = <OcrLine>[];
  for (final row in rows) {
    if (row.length == 1) {
      out.add(row.first);
      continue;
    }
    row.sort((a, b) => a.left.compareTo(b.left));
    // 截图时页面在滚动会留下重影：同一视觉行里，某段文字的横向范围
    // 整个落在另一段里面，那是残影不是内容。真实的两列布局
    //（名称 / 数量）左右是分开的，不会被判成包含。
    // 残影和正常分列（名称 / 数量）在坐标上长得一样，靠内容区分：
    // 残影的字一定来自同行那段正文，正常两列各说各的。
    final kept = <OcrLine>[];
    for (final piece in row) {
      final swallowed = kept.any((k) =>
          piece.left >= k.left - 2 &&
          piece.right <= k.right + 2 &&
          _charOverlap(piece.text, k.text) >= 0.3);
      if (swallowed) continue;
      // 1.9.111：同一视觉行里混进来的杂字块。
      // C1 第 7 步的正文是 1.0 的「加入生抽调味，翻炒均匀后芥蓝装盘备用。」，
      // 行尾粘着一块 0.5 的「J6」；C4 第 14 步开头有面板上的「自选煮饭%158！」。
      // 这些块分值低、字形也不是中文，剔掉以后整行正文就能留着。
      // 只在低分时判，正常的英文正文（A8 那张）分值是 1.0，碰不到。
      if (_isGarbageFragment(piece)) continue;
      kept.add(piece);
    }
    if (kept.isEmpty) continue;
    final buf = StringBuffer();
    for (final piece in kept) {
      final t = piece.text.trim();
      if (t.isEmpty) continue;
      if (buf.isEmpty) {
        buf.write(t);
      } else if (RegExp(numberish).hasMatch(t) ||
          _amountOnly.hasMatch(t) ||
          _cnAmount.hasMatch(t) ||
          _vagueAmount.hasMatch(t)) {
        buf.write(' ');
        buf.write(t);
      } else {
        buf.write(t);
      }
    }
    final conf = _mergedConfidence(kept);
    out.add(OcrLine(
      text: buf.toString(),
      top: row.map((e) => e.top).reduce(math.min),
      bottom: row.map((e) => e.bottom).reduce(math.max),
      left: row.map((e) => e.left).reduce(math.min),
      right: row.map((e) => e.right).reduce(math.max),
      score: conf.score,
      minScore: conf.minScore,
      tile: kept.first.tile,
      alt: conf.alt,
    ));
  }
  out.sort((a, b) {
    final d = a.top.compareTo(b.top);
    return d != 0 ? d : a.left.compareTo(b.left);
  });
  return out;
}

/// 同一视觉行里混进来的杂字块（水印碎片、界面上压着的按钮、截图上的编号）。
///
/// 判据是「低分 + 字形不像正文」，两条都要满足才剔：分值高的不管长什么样
/// 都留着，那是模型确实认出来的内容；分值低的还得带半角符号、大写字母串，
/// 或者以字母开头且短到两三个字（`J6` 这种）才算杂字。
/// 宁可漏掉几块，也别把「2个」「少许」这种数量块当成杂字剔了。
bool _isGarbageFragment(OcrLine piece) {
  final s = piece.score;
  if (s != null && s >= 0.9) return false;
  final t = piece.text.trim();
  if (t.isEmpty) return false;
  if (t.contains('!') || t.contains('！') || t.contains('%')) return true;
  if (RegExp(r'[A-Z]{2,}').hasMatch(t)) return true;
  if (RegExp(r'^[A-Za-z]').hasMatch(t) && t.length <= 3) return true;
  return false;
}
