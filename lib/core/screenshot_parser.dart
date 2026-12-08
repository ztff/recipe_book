import 'dart:math' as math;
import 'dart:ui';

import 'ingredient_rules.dart';
import 'ocr.dart';
import 'vocab.dart';

part 'screenshot_parser_lines.dart';
part 'screenshot_parser_rules.dart';


/// 从手机长截图里解析出来的一道菜。
class ScreenRecipe {
  ScreenRecipe({
    this.name,
    this.nameConfident = false,
    this.description,
    this.ingredients = const [],
    this.steps = const [],
    this.tips,
    this.coverRect,
    this.droppedLines = 0,
  });

  final String? name;
  final bool nameConfident;
  final String? description;
  final List<ScreenIngredient> ingredients;
  final List<ScreenStep> steps;
  final String? tips;

  /// 成品图的位置。长截图通常把成品大图放在最上面、菜名之前，
  /// 这里是在「顶部到第一个步骤」之间找出来的最大空白块。
  final Rect? coverRect;
  final int droppedLines;

  bool get isEmpty =>
      (name == null || name!.isEmpty) && ingredients.isEmpty && steps.isEmpty;

  int get imageCount => steps.where((e) => e.imageRect != null).length;

  String get summary {
    final parts = <String>[];
    if (ingredients.isNotEmpty) parts.add(ingredients.length.toString() + ' 条用料');
    if (steps.isNotEmpty) parts.add(steps.length.toString() + ' 个步骤');
    if (imageCount > 0) parts.add(imageCount.toString() + ' 张步骤图');
    if (tips != null) parts.add('1 段小贴士');
    return parts.isEmpty ? '什么都没认出来' : parts.join('、');
  }
}

class ScreenIngredient {
  ScreenIngredient({
    required this.name,
    this.qty,
    this.unit,
    this.group = '',
    this.low = false,
  });

  /// 主料 / 辅料 / 调料。菜谱自带分组标题时用菜谱的，没有就按常识猜。
  final String group;
  final String name;
  final double? qty;
  final String? unit;

  /// 来源行识别置信度偏低。短词（「一壶」这类）模型偶尔会认成别的字，
  /// 编辑页据此标出来提醒核对。
  final bool low;

  String get display {
    final q = qty == null ? '' : (qty! % 1 == 0 ? qty!.toInt().toString() : qty!.toString());
    if (q.isEmpty) {
      // 没有数字时 unit 里存的是「一段」「适量」这种整串数量
      return unit == null ? name : name + ' ' + unit!;
    }
    return name + ' ' + q + (unit ?? '');
  }
}

class ScreenStep {
  ScreenStep({required this.text, this.imageRect, this.low = false});
  final String text;

  /// 来源行识别置信度偏低，编辑页会标出来。
  final bool low;

  /// 该步骤配图在整张截图里的位置；没检测到就是 null。
  final Rect? imageRect;
}



/// 把整张截图的识别结果解析成一道菜。
/// [rules] 传数据库里的规则集，不传就用内置的。
ScreenRecipe parseScreenRecipe(OcrLayout layout, {IngredientRuleSet? rules}) {
  if (layout.isEmpty) return ScreenRecipe();

  final usable = <OcrLine>[];
  var dropped = 0;
  // 用料区的起点全靠标题行定位，但标题行常常带着界面按钮
  //（「用料  丢进菜篮子」），会被下面的界面词整行吃掉，
  // 所以在过滤之前先把它认出来。
  double? ingTop;
  for (final line in _joinContinuation(_mergeRowFragments(layout.lines))) {
    final t = line.text.trim();
    if (t.isEmpty) continue;
    if (ingTop == null && _isIngredientHeaderLine(t)) {
      ingTop = line.top;
      dropped++;
      continue;
    }
    if (_hasAny(t, _adKeywords) || _hasAny(t, _uiKeywords)) {
      dropped++;
      continue;
    }
    // 状态栏：时钟、电量、信号格之类，不能当成菜名。
    // 只在截图最顶上判，否则用料区里「4」这种只剩数字的数量行会被误杀。
    if (line.top < 150 && _isStatusChrome(t)) {
      dropped++;
      continue;
    }
    usable.add(line);
  }
  if (usable.isEmpty) return ScreenRecipe(droppedLines: dropped);

  double? tipsTop;
  // 步骤头只记「行顶 + 号后面那截」。手机长截图里「第1步 牛腩冷水下锅焯水…」
  // 通常是一整行，号后面的正文不能再丢（1.9.92）。
  final stepHeads = <({double top, String rest, OcrLine line})>[];
  for (final line in usable) {
    final t = line.text.trim();
    if (ingTop == null && _ingredientHeaders.any((h) => t == h || t.startsWith(h))) {
      ingTop = line.top;
      continue;
    }
    if (tipsTop == null && _hasAny(t, _tipsHeaders) && t.length <= 8) {
      tipsTop = line.top;
      continue;
    }
    final m = _stepHeader.firstMatch(t);
    if (m != null) {
      // 号后面可能直接跟正文，也可能只有个冒号，还可能什么都没有。
      final rest = t
          .substring(m.end)
          .replaceFirst(RegExp(r'^[\s：:、,，.．·—\-]+'), '')
          .trim();
      stepHeads.add((top: line.top, rest: rest, line: line));
    }
  }

  // 菜名：最上面那几行里的第一行
  final headLimit = ingTop ?? (usable.length > 3 ? usable[3].top : layout.height.toDouble());
  final headLines = usable.where((e) => e.top < headLimit).toList();
  var name = headLines.isEmpty ? null : headLines.first.text.trim();
  var nameConfident = false;
  String? description;

  // 说明一定紧贴「用料」标题上方，广告和账号名都在更上面。
  // 所以从最靠近用料的一行往前收，遇到断行就停。
  // 广告卡片常常夹在正文和「用料」之间（朴朴超市那种），一行行往上收
  // 会把商品名「上装」当成说明就断掉了。按行距突变切块，取最靠近用料、
  // 且整块都像正文的那一块。
  if (headLines.length > 1) {
    final blocks = <List<OcrLine>>[];
    var cur = <OcrLine>[];
    double? prev;
    for (var i = headLines.length - 1; i >= 1; i--) {
      final line = headLines[i];
      final h = (line.bottom - line.top).clamp(1.0, 400.0);
      if (prev != null && (prev - line.top) > h * 2.4) {
        if (cur.isNotEmpty) blocks.add(cur);
        cur = <OcrLine>[];
      }
      cur.add(line);
      prev = line.top;
    }
    if (cur.isNotEmpty) blocks.add(cur);

    for (final block in blocks) {
      // 紧挨着用料的那一行如果本身就是噪声（广告卡片的「上装」），
      // 说明这一块是广告，整块跳过。
      if (_isNoise(block.first.text.trim())) continue;
      final picked = <OcrLine>[];
      for (final e in block) {
        if (_isNoise(e.text.trim())) break;
        picked.add(e);
      }
      if (picked.isEmpty) continue;
      // 广告卡片里孤零零一行「高弹扩容，不紧勒保暖无束缚」也像中文，
      // 但真正的说明至少是两行连续正文，或者一行够长的句子。
      if (picked.length == 1 && picked.first.text.trim().length < 15) {
        continue;
      }
      // 屏幕宽度造成的折行不算分段：上一行没有句末标点就接上。
      final parts = <String>[];
      for (final e in picked.reversed) {
        final t = e.text.trim();
        if (parts.isNotEmpty && !_endsSentence(parts.last)) {
          parts[parts.length - 1] = parts.last + t;
        } else {
          parts.add(t);
        }
      }
      description = parts.join('\n');
      break;
    }
  }
  final cleaned = cleanDishName(name);
  if (cleaned != null && cleaned != name) {
    name = cleaned;
    nameConfident = true;
  }

  // 用料
  final ingredients = <ScreenIngredient>[];
  if (ingTop != null) {
    final endY = _firstAfter(stepHeads, tipsTop, layout.height.toDouble(), ingTop);
    final ingLines = usable.where((e) => e.top >= ingTop! && e.top < endY).toList();
    var curGroup = '';
    for (var i = 0; i < ingLines.length; i++) {
      final t = ingLines[i].text.trim();
      // 「主料」「调料」这类小标题单独占一行，切换后面几行的归属。
      final head = t.replaceAll(RegExp(r'[：:（(].*$'), '').trim();
      if (head.length <= 4 && kIngredientGroupHeaders.contains(head)) {
        curGroup = head;
        continue;
      }
      if (ingredients.isEmpty && _ingredientHeaders.any((h) => t.contains(h))) continue;

      // 「名称」和「数量」被识别成两行时，数量行会单独出现。
      // 这一步要排在长度过滤之前，否则只认出「4」的那种行会被当成单字丢掉。
      // OCR 偶尔把「一」认成破折号（真机上见过「—壶」），先折回来
      final tq = normalizeCnDash(t);
      final q = _qtyOnly(tq);
      if (q != null && ingredients.isNotEmpty) {
        final last = ingredients.last;
        // 数量和单位可能分两行下来，各自补各自缺的那半。
        final takeQty = q.$1 != null && last.qty == null;
        final takeUnit =
            q.$2 != null && (last.unit == null || last.unit!.isEmpty);
        if (takeQty || takeUnit) {
          ingredients.removeLast();
          ingredients.add(ScreenIngredient(
            name: last.name,
            qty: takeQty ? q.$1 : last.qty,
            unit: takeUnit ? q.$2 : last.unit,
            group: last.group,
            low: last.low || _isLowScore(ingLines[i]),
          ));
          continue;
        }
      }

      if (t.length < 2) continue;
      final parsed = _parseAmount(t);
      if (parsed != null) {
        ingredients.add(ScreenIngredient(
          name: parsed.name,
          qty: parsed.qty,
          unit: parsed.unit,
          group: curGroup,
          low: _isLowScore(ingLines[i]),
        ));
        continue;
      }
      // 「葱 一段」「五花肉 任意多少」「盐 按口味调料」：数量是文字不是数字
      final cn = _cnAmount.firstMatch(tq);
      if (cn != null && (cn.group(1) ?? '').trim().isNotEmpty) {
        final split = _splitCnAmount(cn.group(2) ?? '');
        ingredients.add(ScreenIngredient(
          name: (cn.group(1) ?? '').trim(),
          qty: split.$1,
          unit: split.$2.isEmpty ? null : split.$2,
          group: curGroup,
          low: _isLowScore(ingLines[i]),
        ));
        continue;
      }
      final vague = _vagueAmount.firstMatch(t);
      if (vague != null && (vague.group(1) ?? '').trim().isNotEmpty) {
        ingredients.add(ScreenIngredient(
          name: (vague.group(1) ?? '').trim(),
          unit: vague.group(2),
          group: curGroup,
          low: _isLowScore(ingLines[i]),
        ));
        continue;
      }
      if (t.length <= 20 && !_isJunkName(t)) {
        ingredients.add(ScreenIngredient(
          name: t,
          group: curGroup,
          low: _isLowScore(ingLines[i]),
        ));
      }
    }
  }

  // 成品图只在「顶部一整块没有文字」时才认。
  //
  // 不能拿「最大空白块」兜底：OCR 分不清空白和图片，长截图里用料上方
  // 那片留白、还有夹在中间的广告图，都会被当成成品图。宁可返回 null
  // 让用户自己框，也别给一个框到广告的错候选。
  final firstTextTop = usable.isEmpty ? null : usable.first.top;
  final coverRect = (firstTextTop != null && firstTextTop > 200)
      ? Rect.fromLTRB(
          layout.width * 0.04,
          0,
          layout.width * 0.96,
          firstTextTop,
        )
      : null;

  // 步骤
  final steps = <ScreenStep>[];
  for (var i = 0; i < stepHeads.length; i++) {
    final head = stepHeads[i];
    final startY = head.top;
    final nextTop = i + 1 < stepHeads.length ? stepHeads[i + 1].top : null;
    final endY = math.min(
      nextTop ?? (tipsTop ?? layout.height.toDouble()),
      tipsTop != null && tipsTop > startY ? tipsTop : double.infinity,
    );
    final rows = usable
        .where((e) => e.top > startY && e.top < endY)
        .toList();
    final body = <String>[
      if (head.rest.isNotEmpty && !_isPunctuationNoise(head.rest)) head.rest,
      ...rows
          .map((e) => e.text.trim())
          .where((e) => e.isNotEmpty && !_isPunctuationNoise(e)),
    ];
    final rect = _findImageBlock(layout, startY, endY, body);
    steps.add(ScreenStep(
      text: _joinBySentence(body),
      imageRect: rect,
      low: rows.any(_isLowScore) ||
          (head.rest.isNotEmpty && _isLowScore(head.line)),
    ));
  }

  // 小贴士
  String? tips;
  if (tipsTop != null) {
    final body = usable
        .where((e) => e.top > tipsTop!)
        .map((e) => e.text.trim())
        .where((e) => e.isNotEmpty && !_isPunctuationNoise(e))
        .toList();
    if (body.isNotEmpty) tips = _joinBySentence(body);
  }

  return ScreenRecipe(
    name: name == null ? null : fixTypos(name),
    nameConfident: nameConfident,
    description: description == null ? null : fixTypos(description),
    ingredients: [
      for (final i in ingredients) _finalizeIngredient(i, rules),
    ],
    coverRect: coverRect,
    steps: [
      for (final s in steps)
        ScreenStep(
          text: fixTypos(s.text),
          imageRect: s.imageRect,
          low: s.low,
        ),
    ],
    tips: tips == null ? null : fixTypos(tips),
    droppedLines: dropped,
  );
}

/// OCR 按屏幕宽度断行，一句话常被切成两半。上一行没写完就接上，
/// 只在句末标点处换行，显示出来才像人写的。
String joinBySentence(List<String> lines) => _joinBySentence(lines);

String _joinBySentence(List<String> lines) {
  final parts = <String>[];
  for (final raw in lines) {
    final t = raw.trim();
    if (t.isEmpty) continue;
    if (parts.isNotEmpty && !_endsSentence(parts.last)) {
      parts[parts.length - 1] = parts.last + t;
    } else {
      parts.add(t);
    }
  }
  return parts.join('\n');
}

double _firstAfter(
  List<({double top, String rest, OcrLine line})> stepHeads,
  double? tipsTop,
  double fallback,
  double afterY,
) {
  final candidates = <double>[
    if (stepHeads.isNotEmpty) stepHeads.first.top,
    ?tipsTop,
  ].where((e) => e > afterY).toList()
    ..sort();
  return candidates.isEmpty ? fallback : candidates.first;
}

/// 配图被检测成文字框时，识别结果常是一串标点（「““」这种）。
/// 步骤和小贴士里要把这类行丢掉，否则会挤进正文。
bool _isPunctuationNoise(String text) {
  final t = text.trim();
  if (t.isEmpty) return true;
  final meaningful = RegExp(r'[一-龥A-Za-z0-9]').allMatches(t).length;
  return meaningful == 0;
}

/// 食材名：只要不是乱码（中文占比过低）就收。
bool _isJunkName(String text) {
  final t = text.trim();
  if (t.length < 2) return true;
  final chinese = RegExp(r'[\u4e00-\u9fa5]').allMatches(t).length;
  return chinese < t.length * 0.5;
}

/// 用料标题行。整行等于标题，或者标题后面跟的是界面按钮文字
///（「用料  丢进菜篮子」）。「主料是排骨」这种正文不算。
bool _isIngredientHeaderLine(String text) {
  for (final h in _ingredientHeaders) {
    if (text == h) return true;
    if (text.startsWith(h) && _hasAny(text.substring(h.length), _uiKeywords)) {
      return true;
    }
  }
  return false;
}

/// 明显的识别噪声：太短、或中文占比过低（广告卡上的乱码）。
/// 状态栏/系统界面残留：时钟、电量、信号格、纯编号行。
///
/// 判据是「把数字和标点全去掉以后什么都不剩」，这样
/// 5:07、87%、5:07 87%、12、3. 都会被丢掉，而 500克、20分钟 会留下。
bool _isStatusChrome(String text) {
  if (text.isEmpty) return false;
  final stripped = text.replaceAll(RegExp(r'[0-9:：%．.\-\s+/、]'), '');
  return stripped.isEmpty;
}

/// 片段里有几成的字也在 [host] 里出现过。界面滚动留下的文字残影
/// 通常和正文高度重合，「红薯叶」和「1把」这种正常分列几乎为 0。
double _charOverlap(String piece, String host) {
  final chars = piece.replaceAll(RegExp(r'[\s，。、！？：；（）()·]'), '').split('');
  if (chars.isEmpty) return 0;
  final hostSet = host.split('').toSet();
  final hit = chars.where(hostSet.contains).length;
  return hit / chars.length;
}

/// 这行是不是说完了（句末标点）。用来判断下一行是折行还是新段落。
bool _endsSentence(String s) {
  if (s.isEmpty) return true;
  return RegExp(r'[。！？!?…~～」》）)]$').hasMatch(s);
}

bool _isNoise(String text) {
  final t = text.trim();
  if (t.length < 8) return true;
  final chinese = RegExp(r'[\u4e00-\u9fa5]').allMatches(t).length;
  return chinese < t.length * 0.6;
}

/// 词法解析完再统一修错字、补分组、补量具。
/// 菜谱自己写了分组的就尊重菜谱，没写的按常识猜。
ScreenIngredient _finalizeIngredient(ScreenIngredient i, IngredientRuleSet? rules) {
  final name = fixTypos(i.name);
  final rule = (rules ?? IngredientRuleSet.builtin).lookup(name);

  // 菜谱自己写了分组的最优先，其次是数据库规则，最后才按常识猜。
  final grp = i.group.isNotEmpty
      ? i.group
      : (rule != null && rule.grp.isNotEmpty
          ? rule.grp
          : guessIngredientGroup(name));

  // 命中规则就完全按规则来：规则里的单位是空的，意思就是「这个别补」。
  final blank = i.unit == null || i.unit!.trim().isEmpty;
  final String? unit;
  if (rule != null) {
    // 没有数量就不补单位：「料酒」没写量补个「汤匙」只会误导
    final canFill = i.qty != null;
    unit = blank && canFill && rule.unit.isNotEmpty ? rule.unit : i.unit;
  } else {
    unit = guessIngredientUnit(name, i.qty, i.unit);
  }
  // 名字尾巴上挂着的「一」「半」，其实是数量。
  final fixed = splitTrailingQuantity(name, unit, i.qty);
  return ScreenIngredient(
    name: fixed.name,
    qty: fixed.qty,
    unit: unit,
    group: grp,
    // 这里也要带上：重建对象时漏掉 low，前面算出来的低置信标记就白算了。
    low: i.low,
  );
}

ScreenIngredient? _parseAmount(String source) {
  final text = normalizeCnDash(source);
  final m = _ingredientAmount.firstMatch(text);
  if (m == null) return null;
  // 「2~3片」这种区间只取下限，和 _amountOnly 分支保持一致。
  final low = (m.group(2) ?? '').split(RegExp(r'[~\-—]')).first.trim();
  final qty = double.tryParse(low);
  if (qty == null) return null;
  final name = (m.group(1) ?? '').trim();
  if (name.isEmpty) return null;
  return ScreenIngredient(name: name, qty: qty, unit: m.group(3));
}

/// 在一段区域里找出最大的「没有文字」的空白块，大概率就是配图。
Rect? _findImageBlock(OcrLayout layout, double startY, double endY, List<String> body) {
  final occupied = <List<double>>[];
  for (final line in layout.lines) {
    if (line.bottom < startY || line.top > endY) continue;
    occupied.add([line.top, line.bottom]);
  }
  occupied.sort((a, b) => a[0].compareTo(b[0]));
  final merged = <List<double>>[];
  for (final o in occupied) {
    if (merged.isEmpty || o[0] > merged.last[1] + 6) {
      merged.add([o[0], o[1]]);
    } else {
      merged.last[1] = math.max(merged.last[1], o[1]);
    }
  }

  const minGap = 140.0;
  var bestGap = 0.0;
  var bestTop = 0.0;
  var cursor = startY;
  void consider(double gap, double top) {
    if (gap > bestGap) {
      bestGap = gap;
      bestTop = top;
    }
  }

  for (final m in merged) {
    consider(m[0] - cursor, cursor);
    cursor = math.max(cursor, m[1]);
  }
  consider(endY - cursor, cursor);
  if (bestGap < minGap) return null;

  final bottom = math.min(bestTop + bestGap, endY);
  return Rect.fromLTRB(
    layout.width * 0.04,
    bestTop,
    layout.width * 0.96,
    bottom,
  );
}

/// 把「脆嫩好吃的清炒红薯叶，拿肉都不换！」压成「清炒红薯叶」。
String? cleanDishName(String? raw) {
  if (raw == null) return null;
  var s = raw.trim();
  if (s.isEmpty) return null;
  s = s.replaceAll(RegExp(r'^[\s\d.、]+'), '');

  const dishWords = [
    '炒', '炖', '煮', '蒸', '烧', '焖', '烤', '拌', '炸', '煎', '卤', '熬', '煲', '焗',
    '汤', '粥', '面', '饭', '饼', '包子', '饺子', '卷', '丝', '片', '丁', '块', '羹',
    '鸡', '鸭', '牛', '羊', '猪', '鱼', '虾', '蟹', '蛋', '豆腐', '肉', '菜', '叶',
    '瓜', '椒', '菇', '藕', '茄', '笋', '豆', '萝卜', '土豆', '排骨', '土豆丝',
  ];

  final segments = s
      .split(RegExp(r'[，,。！!？?；;、|\s]+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (segments.isEmpty) return null;

  String? best;
  var bestScore = 0;
  for (final seg in segments) {
    final cleaned = seg.trim();
    if (cleaned.length < 2 || cleaned.length > 12) continue;
    var score = 0;
    for (final w in dishWords) {
      if (cleaned.contains(w)) score += w.length;
    }
    if (score > bestScore) {
      bestScore = score;
      best = cleaned;
    }
  }
  if (best == null || bestScore == 0) return null;

  // 「脆嫩好吃的清炒红薯叶」这种标题：从最后一个烹饪动词往前留一个字截断
  const verbs = ['炒', '炖', '煮', '蒸', '烧', '焖', '烤', '拌', '炸', '煎', '卤', '熬', '煲', '焗'];
  if (best.length > 6) {
    for (final v in verbs) {
      final idx = best.indexOf(v);
      if (idx > 2 && best.length - idx <= 8) {
        final start = math.max(0, idx - 1);
        final cut = best.substring(start);
        if (cut.length >= 2) return cut;
      }
    }
  }
  return best;
}
