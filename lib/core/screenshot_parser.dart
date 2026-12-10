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
    this.stepsFallback = false,
  });

  final String? name;
  final bool nameConfident;
  final String? description;
  final List<ScreenIngredient> ingredients;
  final List<ScreenStep> steps;
  final String? tips;

  /// 步骤是按段落切的，不是按「第N步」切的（图上没认出步骤号）。
  /// 复核页据此换个说法，别让用户以为原文就长这样。
  final bool stepsFallback;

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
    final q = qty == null
        ? ''
        : (qty! % 1 == 0 ? qty!.toInt().toString() : qty!.toString());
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

/// 紧跟数字的量词：`2个中等大小` 是数量不是步骤标题，`2煎香午餐肉` 才是。
const Set<String> _measureHeads = {
  '个',
  '只',
  '片',
  '根',
  '棵',
  '把',
  '勺',
  '碗',
  '杯',
  '块',
  '条',
  '瓣',
  '颗',
  '粒',
  '包',
  '袋',
  '瓶',
  '盒',
  '张',
  '朵',
  '克',
  '斤',
  '两',
  '升',
  '段',
  '壶',
  '盅',
  '碟',
  '罐',
  '扎',
  '筒',
  '铲',
  '盘',
  '层',
  '捏',
  '人',
  '分',
  '秒',
  '小',
  '大',
  '半',
  'g',
  'G',
  'm',
  'k',
  '即',
  '次',
};

/// 找右侧「贴士」那一列的左边界；没有返回 null。
///
/// 判据是「列名本身在行首、且明显靠右」。单看某一行间隙分不出栏和
/// 「名称 + 数量」，但列名只有一两个，很好认；认到之后整列按 x 对齐剔除。
double? _tipsColumnLeft(List<OcrLine> rows, int width) {
  for (final line in rows) {
    final t = line.text.trim();
    if (t.isEmpty || t.length > 8) continue;
    if (!_isTipsHeaderLine(t)) continue;
    if (!_isSideColumn(line, rows, width)) continue;
    return line.left;
  }
  return null;
}

/// 行高的中位数。用来判断某一行是不是明显的大字标题。
double _medianLineHeight(List<OcrLine> rows) {
  if (rows.isEmpty) return 0;
  final hs = rows.map((e) => (e.bottom - e.top).clamp(1.0, 400.0)).toList()
    ..sort();
  return hs[hs.length ~/ 2];
}

/// 这一行是不是「小贴士」的标题行。
///
/// 不能用「包含」判。两栏海报里右侧那一列列名会被合并进左侧的标题行，
/// 变成「2煎香午餐肉贴士」这种，含「贴士」但整行是正文。要求标题词出现在
/// 行首、且后面只剩标点；后面还跟着字的（「贴士：少放盐」）算内容行。
bool _isTipsHeaderLine(String t) {
  final s = t.replaceFirst(RegExp(r'^[\s!-/:-@\[-`{-~。，、；：？！…—·《》〈〉]+'), '');
  for (final h in _tipsHeaders) {
    if (s.length < h.length) continue;
    if (s.substring(0, h.length).toLowerCase() != h.toLowerCase()) continue;
    final rest = s
        .substring(h.length)
        .replaceAll(RegExp(r'[\s!-/:-@\[-`{-~。，、；：？！…—·《》〈〉“”‘’（）【】]'), '');
    if (rest.isEmpty) return true;
  }
  return false;
}

/// 「小贴士」写在一行里：`小贴士：番茄炒出汁是关键，喜欢酸甜口可多加一点糖`。
///
/// `_isTipsHeaderLine` 要求标题词后面只剩标点，这种带着正文的写法它不认，
/// 于是整行掉进步骤区。判据反过来：行首是标题词、紧跟冒号、冒号后面还有字。
bool _isTipsInlineLine(String t) {
  final s = t.replaceFirst(RegExp(r'^[\s!-/:-@\[-`{-~。，、；：？！…—·《》〈〉]+'), '');
  for (final h in _tipsHeaders) {
    if (s.length <= h.length + 1) continue;
    if (s.substring(0, h.length).toLowerCase() != h.toLowerCase()) continue;
    final rest = s.substring(h.length).trimLeft();
    if (!rest.startsWith('：') && !rest.startsWith(':')) continue;
    // 冒号后面要真的有内容，不然就是纯标题行，归 _isTipsHeaderLine 管
    if (rest.substring(1).trim().isEmpty) return false;
    return true;
  }
  return false;
}

/// 小贴士区的收尾标记。
///
/// 小贴士只有上界没有下界，长截图底下接着是浏览数、作者的其他菜谱、
/// 别人做的作品、评论区，全被当贴士收进来。C1 那条开头是对的：
/// 「腌制牛肉时，若是没有沙茶酱……」六行；再往下一行就是
/// 「11.9万浏览9137收藏采谱创建于2021-2-14」，之后整页界面全进来了。
/// 撞到这类行就停收。
///
/// 判据只挑不可能出现在菜谱正文里的形态：带「浏览」「创建于」「个作品」
/// 这种，或者评论区的时间戳「8天前」。像「收藏」这种单字眼不放进来——
/// 「做好后收藏起来」是正常的做菜建议。
final RegExp _tipsTail = RegExp(
  r'\d+(?:\.\d+)?\s*万?\s*浏览' // 11.9万浏览
  r'|创建于\s*\d{2,4}'
  r'|\d+\s*个作品'
  r'|作者其他菜谱'
  r'|大家做的这道菜'
  r'|\d+\s*[天日]前\s*$' // 评论区时间戳
  r'|已收藏|传作品|去发布'
  r'|京东自营|旗舰店',
);

bool _isTipsTailLine(String t) => _tipsTail.hasMatch(t.trim());

/// 判断这一行是不是右侧窄栏里的列名，而不是整篇的分区标题。
///
/// 两栏海报常在右侧单起一列「贴士」，那是每一步的小提示；把它当成
/// 「小贴士」区的起点，从它往下的正文就全被划进 tips，步骤一条不剩。
/// 分区标题一定和正文共用一条左边线，窄栏列名明显靠右，用左边界排掉。
///
/// A6 那张奶香泡菜炒饭：正文 left≈620，右侧「贴士」left=902，图宽 1122，
/// 偏了 25%。行数太少时中位数不可靠，直接不判。
bool _isSideColumn(OcrLine line, List<OcrLine> rows, int width) {
  if (rows.length < 6 || width <= 0) return false;
  final lefts = rows.map((e) => e.left).toList()..sort();
  final median = lefts[lefts.length ~/ 2];
  return line.left > median + width * 0.12;
}

/// 贴在步骤图上的字（水印、贴纸、界面浮层）不是菜谱正文。
///
/// 分值低到底的（< 0.6）在真机留档里没有一条是正文：C3 首步的
/// 「汤与特酒一汤文酱业」是 0.4，A3 那串倒计时数字是 0.5。
/// 0.6–0.9 这段分不清，得看字形：中文菜谱正文不会写「牛气冲头!」
/// 或者「OREI」这种半角符号加大写字母串。
bool _isStickerText(OcrLine line) {
  final s = line.score ?? 1;
  if (s < 0.6) return true;
  if (s >= 0.9) return false;
  final t = line.text.trim();
  if (t.contains('!') || t.contains('！') || t.contains('%')) return true;
  if (RegExp(r'[A-Z]{2,}').hasMatch(t)) return true;
  // 没有中文句读的短串。水印、界面按钮、倒计时数字都是这种写法，
  // 菜谱正文几乎不会写一句不带标点的话。C1 剩下的「晶魅油成拍照开吃」
  // 就是这么漏下来的：杂字被剔掉以后，剩下的中文把整行分数拉到 0.7，
  // 单看分数已经分不出来。
  if (t.length <= 12 && !RegExp(r'[，。、；：,.;:]').hasMatch(t)) return true;
  return false;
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
  // 两栏海报右栏那一列（列名「贴士」）是每一步的小提示，不是正文。
  // 它和左栏标题落在同一条水平线上，合并时就拼成了「2煎香午餐肉贴士」，
  // 之后整篇都被当成小贴士区。先按列名定位这一列，整列剔掉再合并。
  //
  // 只认「列名在行首 + 明显靠右」的图，正常整篇小贴士标题和正文左对齐，
  // 不会命中，也就不会误删正文。
  final columnLeft = _tipsColumnLeft(layout.lines, layout.width);
  final source = columnLeft == null
      ? layout.lines
      : layout.lines
            .where((e) => (e.left - columnLeft).abs() > layout.width * 0.015)
            .toList();
  for (final line in _joinContinuation(_mergeRowFragments(source))) {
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
  // 1.9.111：`小贴士：番茄炒出汁是关键` 这种「标题 + 冒号 + 正文」写在同一行的，
  // 以前两边都不认——`_isTipsHeaderLine` 要求标题词后面只剩标点，它后面还有正文，
  // 于是这行落进步骤区，成了最后那一步。这里单独认一行式的写法。
  var tipsInline = false;
  // 步骤头只记「行顶 + 号后面那截」。手机长截图里「第1步 牛腩冷水下锅焯水…」
  // 通常是一整行，号后面的正文不能再丢（1.9.92）。
  final stepHeads = <({double top, String rest, OcrLine line})>[];
  for (final line in usable) {
    final t = line.text.trim();
    if (ingTop == null &&
        _ingredientHeaders.any((h) => t == h || t.startsWith(h))) {
      ingTop = line.top;
      continue;
    }
    if (tipsTop == null &&
        _isTipsHeaderLine(t) &&
        t.length <= 8 &&
        !_isSideColumn(line, usable, layout.width)) {
      tipsTop = line.top;
      continue;
    }
    if (tipsTop == null && _isTipsInlineLine(t)) {
      tipsTop = line.top;
      tipsInline = true;
      continue;
    }
    var m = _stepHeader.firstMatch(t);
    var bare = false;
    if (m == null) {
      // 海报式编号：数字和标题之间没有分隔符（「2煎香午餐肉」）。
      // 数量行也长这样（「2个中等大小」），所以要求紧跟的是汉字、不以量词
      // 开头，且去掉编号后还有 4 个字。
      final num = RegExp(r'^\d{1,2}').firstMatch(t);
      // 编号只可能是 1–30：海报最多十几步。下厨房的「83综会评分」也能凑成
      // 「83 + 综会评分」（4 个汉字），不加这道上限就会被当成步骤头，
      // 还会把用料区的下边界顶到它下面去。
      final numValue = int.tryParse(num?.group(0) ?? '') ?? 0;
      if (num != null &&
          num.end < t.length &&
          numValue >= 1 &&
          numValue <= 30) {
        // 编号后面可能先跟一个点再是标题（海报常写成「2·煎香午餐肉」）。
        // 识别层给窄框补过左边界之后，这个点有时会留在框里变成「，煎香午餐肉」，
        // 所以先剥掉前导标点再判首字，否则整条步骤头认不出来。
        final rest = t
            .substring(num.end)
            .replaceFirst(RegExp(r'^[\s：:、,，.．·—\-）)】\]]+'), '');
        if (rest.isNotEmpty) {
          final c = rest.codeUnitAt(0);
          final chinese = c >= 0x4e00 && c <= 0x9fff;
          if (chinese && rest.length >= 4 && !_measureHeads.contains(rest[0])) {
            m = num;
            bare = true;
          }
        }
      }
    }
    if (m != null) {
      // 1.9.97：纯数字 / 圈号这类编号，只认「用料」区之后的。
      // 用料表本身也可能写成「1. 五花肉 300 克（切块）」，长度护栏挡不住全部。
      final head = m.group(0)!;
      final numbered = !head.startsWith('第') && !head.startsWith('步骤');
      // 海报式编号的匹配覆盖了整行，截断位置得用编号本身的长度；
      // 其他分支的编号后面还有标点，用 m.end 才对。
      final cut = bare ? head.length : m.end;
      final rest0 = t
          .substring(cut)
          .replaceFirst(RegExp(r'^[\s：:、,，.．·—\-]+'), '')
          .trim();
      if (numbered) {
        // 编号型的三道闸：小贴士里的「1.」「2.」是提示条目，不是步骤；
        // 太短的不像正文；能被当成「名称 + 数量」的，是用料行。
        // 但含动作词的要放行——「加入1又1/2大匙红油豆瓣酱」长得像用量，其实是做法。
        final tips = tipsTop;
        if (tips != null && (tipsInline ? line.top >= tips : line.top > tips)) {
          continue;
        }
        if (bare) {
          if (rest0.length < 4) continue;
        } else if (rest0.length < 8) {
          continue;
        }
        if (_parseAmount(rest0) != null && !_hasStepVerb(rest0)) continue;
      }
      // 号后面可能直接跟正文，也可能只有个冒号，还可能什么都没有。
      final rest = rest0;
      stepHeads.add((top: line.top, rest: rest, line: line));
    }
  }

  // 1.9.97：整篇一个步骤头都没有时的退路。
  //
  // 低清截图上「第1步」这三个字经常被整段读丢（压测 B4：六条正文几乎一字不差，
  // 却因为没有头直接变成 0 步、复核页一张卡都不给）。这时按行距把用料之后的正文
  // 切段当步骤 —— 宁可分段粗一点，也别让用户看到"什么都没识别出来"。
  //
  // 只在零步骤头时启用，且要求切出 ≥2 段、每段 ≥8 字，避免把一句正文拆成好几步。
  var stepsFallback = false;
  if (stepHeads.isEmpty) {
    final anchor = ingTop != null
        ? null
        : (usable.length > 2 ? usable[1] : null);
    final floor = ingTop ?? anchor?.top;
    // 没有「用料」标题时地板只能落到第二行，可这行常常是菜名或大标题。
    // 字号明显大于正文、又只有几个字（中文菜名一般不超过 8 个），说明下面
    // 还混着标题和海报文案，按行距硬切只会切出一堆糊段（A6 那张两栏海报
    // 切出「翻炒均匀。」这种），不如 0 步让用户手填。英文图那一行是长标题，
    // 不会命中，fallback 照常。
    final anchorText = anchor?.text.trim() ?? '';
    final bigTitle =
        anchor != null &&
        anchor.height > _medianLineHeight(usable) * 1.8 &&
        anchorText.length <= 8;
    if (floor != null && !bigTitle) {
      final tips = tipsTop;
      final bodyLines = usable
          .where((e) => e.top > floor && (tips == null || e.top < tips))
          .toList();
      if (bodyLines.length >= 3) {
        final blocks = <List<OcrLine>>[];
        var cur = <OcrLine>[];
        double? prevTop;
        for (final line in bodyLines) {
          final h = (line.bottom - line.top).clamp(1.0, 400.0);
          if (prevTop != null && (line.top - prevTop) > h * 1.8) {
            if (cur.isNotEmpty) blocks.add(cur);
            cur = <OcrLine>[];
          }
          cur.add(line);
          prevTop = line.top;
        }
        if (cur.isNotEmpty) blocks.add(cur);
        final kept = blocks
            .where((b) => b.map((e) => e.text.trim()).join().length >= 8)
            .toList();
        if (kept.length >= 2) {
          for (final b in kept) {
            // 段首行要自己带进 rest：下面取 rows 用的是 top > startY，
            // 块首行正好卡在边界上，不放进 rest 就会丢掉每段的第一句。
            stepHeads.add((
              top: b.first.top,
              rest: b.first.text.trim(),
              line: b.first,
            ));
          }
          stepsFallback = true;
        }
      }
    }
  }

  // 菜名：最上面那几行里的第一行
  final headLimit =
      ingTop ?? (usable.length > 3 ? usable[3].top : layout.height.toDouble());
  final headLines = usable.where((e) => e.top < headLimit).toList();

  // 1.9.116（B15-4）：头部第一行经常不是菜名。
  //
  // A1 对话截图的第一行是发送者残留 `豆包〉`（被 _looksLikeChrome 判掉了），
  // 真正的菜名 `孜然土豆炒牛肉` 在下面两行，结果整栏是空的 —— 用户得自己敲。
  // 旧逻辑只试 headLines.first，试不到就留空（1.9.106 的「宁可空着」）。
  //
  // 边界收得很紧，宁可漏也不能认错：
  //   - 只看头部前三行，不往下翻（A3 的真菜名压根不在 OCR 结果里，
  //     往下翻会捞到 `酒拌匀腌制15分钟` 这种折行尾巴）
  //   - 至少 4 个字（`牛肉`、`炒鸡蛋` 是折行和栏内小标题，不是菜名）
  //   - 不含句读（长句和用料清单都带逗号）
  //   - 不含做法动词（`_stepVerbs` 收的是「拌匀 / 洗净 / 切块」这类，
  //     折行尾巴几乎必然命中）
  //   - 还要自己过 cleanDishName 的菜名打分（含烹饪动词或食材字）
  // 一个都试不出来仍然回退到 headLines.first，交给下面的 _looksLikeChrome 判空。
  OcrLine? nameLine;
  for (final line in headLines.take(3)) {
    final t = line.text.trim();
    if (t.length < 4 || t.length > 14) continue;
    if (RegExp(r'[，,。；;、|：:]').hasMatch(t)) continue;
    if (_looksLikeChrome(t) || _isSectionWord(t)) continue;
    if (_hasStepVerb(t)) continue;
    // 必须整行就是菜名，不能是「从一行里挑出一个段」。
    // 两栏海报被 _mergeRowFragments 并成 `炒鸡蛋 4炒番茄` 时，
    // cleanDishName 会挑出「炒鸡蛋」——那是栏目标题，不是菜名。
    if (cleanDishName(t) != t) continue;
    nameLine = line;
    break;
  }
  final head = nameLine ?? (headLines.isEmpty ? null : headLines.first);
  var name = head?.text.trim();
  var nameConfident = false;

  // 1.9.106：头部第一行经常根本不是菜名。
  //
  // `headLines.first` 是「用料区上方最靠上的一行」，截图最顶上往往是状态栏
  // 和页面章节标题。真机留档里三条现成的反例：
  //   A2 下厨房步骤页 → `09:30Q6565`（状态栏时钟 + 电量残留）
  //   A3 下厨房详情   → `步骤4`（章节标题）
  //   A7 拼图         → `照烧汁（一人份）：2勺生抽|1勺蚝油`（调料配方块）
  // 这些全都被当成了菜名，用户打开复核页第一眼看到的就是它们。
  //
  // 这里不做「猜一个更好的」——三张图里真正的大标题都不在 OCR 结果里。
  // 认不出就置 null，让编辑页留空等用户填，比预填一个时间戳诚实。
  if (name != null && _looksLikeChrome(name)) name = null;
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
        // 1.9.118：说明区不能吃进步骤。
        //
        // A5 那张纯文字海报没有「用料」标题，`headLimit` 只能退到第四行，
        // 头部三行就成了「回锅肉美味做法 / 快动手做起 / 1、连皮猪肉，去毛洗净…」——
        // 第三步其实是第一条步骤，却被当成说明收进去，详情页标题下面
        // 原样重复一遍第一步。撞到步骤头就断掉，这一块也就空了。
        if (_stepHeader.hasMatch(e.text.trim())) break;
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
    final endY = _firstAfter(
      stepHeads,
      tipsTop,
      layout.height.toDouble(),
      ingTop,
    );
    final ingLines = usable
        .where((e) => e.top >= ingTop! && e.top < endY)
        .toList();
    var curGroup = '';

    // 1.9.107：「4片」「半个」这种只剩数量的一行，是数量列掉下来了。
    //
    // 用料区是两列排的：左边菜名、右边数量。两列的 y 只差一两像素，
    // 排序后谁先谁后是随机的。原来的处理只在「上一行还缺数量」时才合并，
    // 于是上一行已经齐了的时候（B1 的洋葱已经拿到「半个」），
    // 下一个数量行 `4片` 就没人接，掉到下面被当成用料名，
    // 再被 `_finalizeIngredient` 把「片」剥成单位，最后留下一条叫「4」的用料。
    // B1 / B2 / B5 / B6 / B7 五张合成样本全中。
    //
    // 现在挂不上的数量先攥在手里（pending），等下一行菜名来认领；
    // 窗口只有一个行高多一点——数量列和它的菜名是同一行的两列，
    // 跨不过去。过窗口就丢掉：宁可少一条数量，也别把「4片」挂到三道菜之后的白胡椒粉上。
    final medH = _medianLineHeight(ingLines) <= 0
        ? 40.0
        : _medianLineHeight(ingLines);
    (double?, String?)? pendingQty;
    double? pendingTop;

    (double?, String?) takePending(double top) {
      final p = pendingQty;
      final pt = pendingTop;
      if (p == null || pt == null) return (null, null);
      if ((top - pt).abs() > medH * 1.6) return (null, null);
      pendingQty = null;
      pendingTop = null;
      return p;
    }

    for (var i = 0; i < ingLines.length; i++) {
      final rawLine = ingLines[i].text.trim();
      // 1.9.110：括号说明被切开之后，尾巴那半截会单独成行。
      // C3 的 `毫升容量的勺)` 就是，它还会顺手把下一行的「3克」抓成自己的数量。
      if (_isBracketTail(rawLine)) continue;
      final t = _cutBracket(rawLine);
      if (t.isEmpty) continue;
      // 「主料」「调料」这类小标题单独占一行，切换后面几行的归属。
      final head = t.replaceAll(RegExp(r'[：:（(].*$'), '').trim();
      if (head.length <= 4 && kIngredientGroupHeaders.contains(head)) {
        curGroup = head;
        continue;
      }
      // 1.9.116：段落小标题不管落在用料区哪个位置，都不是一条用料。
      //
      // 这里原来是 `if (ingredients.isEmpty && _ingredientHeaders.any(contains))`，
      // 只在用料区最前面生效。真机的版面是「主料 / 牛肉 / 原料 / 番茄」这种，
      // 第二个小标题出现时 `ingredients` 已经非空，`contains` 那道闸直接失效，
      // 「原料」就掉到下面 628 行被当成食材名收进来。
      //
      // 现在换成两道精确判定：整行等于标题词（[_isSectionWord]），
      // 或者标题词后面紧跟界面按钮文字（[_isIngredientHeaderLine]，
      // 真机见过「用料  丢进菜篮子」）。都用整行 / 后缀比对，不做裸 `contains`，
      // 否则「调料包」「材料包」这种真食材会被误伤。
      if (_isSectionWord(t) || _isIngredientHeaderLine(t)) continue;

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
          ingredients.add(
            ScreenIngredient(
              name: last.name,
              qty: takeQty ? q.$1 : last.qty,
              unit: takeUnit ? q.$2 : last.unit,
              group: last.group,
              low: last.low || _isLowScore(ingLines[i]),
            ),
          );
          continue;
        }
        // 上一行已经齐了：这多半是同一行左边的菜名还没到。攥住，等它来认领。
        // 认领不到就在窗口外自动作废，绝不会落成一条用料。
        pendingQty = q;
        pendingTop = ingLines[i].top;
        continue;
      }
      if (q != null) {
        // 一条用料都还没有时也一样：先攥着，「牛腩」马上就到。
        pendingQty = q;
        pendingTop = ingLines[i].top;
        continue;
      }

      if (t.length < 2) continue;
      final parsed = _parseAmount(t);
      if (parsed != null) {
        // 1.9.116：「步骤 5 分钟」这种标题带数字的行，别当成名字 + 数量。
        if (_isSectionWord(parsed.name)) continue;
        final p = takePending(ingLines[i].top);
        ingredients.add(
          ScreenIngredient(
            name: parsed.name,
            qty: parsed.qty ?? p.$1,
            unit: parsed.unit ?? p.$2,
            group: curGroup,
            low: _isLowScore(ingLines[i]),
          ),
        );
        continue;
      }
      // 「葱 一段」「五花肉 任意多少」「盐 按口味调料」：数量是文字不是数字
      final cn = _cnAmount.firstMatch(tq);
      if (cn != null && (cn.group(1) ?? '').trim().isNotEmpty) {
        // 1.9.116：「原料 一大把」这种标题 + 中文数量，同样不是食材。
        if (_isSectionWord((cn.group(1) ?? '').trim())) continue;
        final split = _splitCnAmount(cn.group(2) ?? '');
        final p = takePending(ingLines[i].top);
        ingredients.add(
          ScreenIngredient(
            name: (cn.group(1) ?? '').trim(),
            qty: split.$1 ?? p.$1,
            unit: split.$2.isEmpty ? p.$2 : split.$2,
            group: curGroup,
            low: _isLowScore(ingLines[i]),
          ),
        );
        continue;
      }
      final vague = _vagueAmount.firstMatch(t);
      if (vague != null && (vague.group(1) ?? '').trim().isNotEmpty) {
        final nm = (vague.group(1) ?? '').trim();
        // 单个字的名字只在白名单里才收：「脱」认崩的不能当一条用料。
        if (_isSingleCharNoise(nm)) continue;
        // 1.9.116：「步骤 适量」「原料 少许」是标题带个占位数量，不是食材。
        // 真机上番茄牛腩汤那条「步骤 —— 数量空 —— 克」就是这一步放进去的。
        if (_isSectionWord(nm)) continue;
        final p = takePending(ingLines[i].top);
        ingredients.add(
          ScreenIngredient(
            name: nm,
            qty: p.$1,
            unit: vague.group(2) ?? p.$2,
            group: curGroup,
            low: _isLowScore(ingLines[i]),
          ),
        );
        continue;
      }
      if (t.length <= 20 && !_isJunkName(t)) {
        if (_isSingleCharNoise(t)) continue;
        final p = takePending(ingLines[i].top);
        ingredients.add(
          ScreenIngredient(
            name: t,
            qty: p.$1,
            unit: p.$2,
            group: curGroup,
            low: _isLowScore(ingLines[i]),
          ),
        );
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
      ? Rect.fromLTRB(layout.width * 0.04, 0, layout.width * 0.96, firstTextTop)
      : null;

  // 步骤
  final steps = <ScreenStep>[];
  // 纯晒图步骤（下厨房图下只印「成品照」「拍照2」）只整篇 ≥3 步时才判：
  // 两步的短菜谱本来就可能只有几个字，判据会误伤。
  final dropThinSteps = stepHeads.length >= 3;
  for (var i = 0; i < stepHeads.length; i++) {
    final head = stepHeads[i];
    final startY = head.top;
    final nextTop = i + 1 < stepHeads.length ? stepHeads[i + 1].top : null;
    final endY = math.min(
      nextTop ?? (tipsTop ?? layout.height.toDouble()),
      tipsTop != null && tipsTop > startY ? tipsTop : double.infinity,
    );
    // 步骤图上面常压着贴纸字（C1 第 13 步的「牛气冲天！」「芥蓝炒牛肉」），
    // 这些字明显靠右、字号也乱，按侧栏剔掉，剩下的才可能是正文。
    //
    // 1.9.111：靠右的剔得掉，压在正文中间的那些剔不掉——C1 的水印 left 从 85 起，
    // 和正文共用一条左边线。这类字有两个可以落地的特征：
    // 一是分值极低，真机留档里 0.4–0.5 的没有一条是正文（都是水印碎片、
    // 倒计时数字、识别崩掉的整行）；二是带半角符号或大写字母串，
    // 中文菜谱正文不会出现「牛气冲头!」「OREI」这种排法。
    // 单看分值不行：C1 第 8 步正文是 1.0，被压在旁边的 0.5 的「J6」
    // 拖成 0.5，按分值丢就把正文一起丢了。所以低到 0.6 以下才直接丢，
    // 0.6–0.9 这段还要带上乱码特征才丢。
    final rows = usable
        .where((e) => e.top > startY && e.top < endY)
        .where((e) => !_isSideColumn(e, usable, layout.width))
        .where((e) => !_isStickerText(e))
        // 「烹饪步骤」这种分区标题单独占一行，夹在两步之间时会被当成上一步的正文。
        // A3 那张就有一行，接在「…腌制15分钟」后面，读起来像一句话的下半截。
        .where((e) => !_sectionWords.contains(e.text.trim()))
        // 界面上的计时器读数（`00.00:00`、`00:60.20`）。这一串数字被当成正文
        // 接在步骤后面，`倒入橄榄油：00.00:00` 就是这么来的。
        // 「500克」「20分钟」这种带着单位的不受影响。
        .where((e) => !_isStatusChrome(e.text.trim()))
        .toList();
    final body = <String>[
      if (head.rest.isNotEmpty && !_isPunctuationNoise(head.rest))
        _asStepTitle(head.rest, head.line, rows),
      ...rows
          .map((e) => _stripStrayLead(e.text.trim()))
          .where((e) => e.isNotEmpty && !_isPunctuationNoise(e)),
    ];
    final text = _joinBySentence(body);
    if (dropThinSteps && _isThinStep(text)) continue;
    // 退化切段时不给配图：段边界本来就不准，框出来的多半是空白或下一段的内容。
    final rect = stepsFallback
        ? null
        : _findImageBlock(layout, startY, endY, body);
    steps.add(
      ScreenStep(
        text: text,
        imageRect: rect,
        low:
            rows.any(_isLowScore) ||
            (head.rest.isNotEmpty && _isLowScore(head.line)),
      ),
    );
  }

  // 小贴士
  String? tips;
  if (tipsTop != null) {
    final body = <String>[];
    for (final e in usable) {
      // 一行式的（`小贴士：番茄炒出汁是关键`）要从它自己开始收，
      // 但纯标题行不能收进正文，否则会多出一个「小贴士」开头。
      if (tipsInline ? e.top < tipsTop : e.top <= tipsTop) continue;
      final t = e.text.trim();
      if (t.isEmpty || _isPunctuationNoise(t)) continue;
      if (_isTipsHeaderLine(t)) continue;
      // 小贴士没有下界，往下接着的是浏览数、作者其他菜谱、评论区。
      // 撞到第一条就停，不能只是跳过——后面的行还得继续被跳，不如断掉。
      if (_isTipsTailLine(t)) break;
      body.add(t);
    }
    if (body.isNotEmpty) {
      final joined = _joinBySentence(body);
      tips = joined;
      // 一行式的那条，正文里还带着「小贴士：」这个标签，剥掉——标签是标签，
      // 内容归内容，不然复核页的小贴士栏会自己也喊一遍「小贴士」。
      if (tipsInline) {
        var s = joined;
        for (final h in _tipsHeaders) {
          if (s.toLowerCase().startsWith(h.toLowerCase())) {
            s = s.substring(h.length).trimLeft();
            if (s.startsWith('：') || s.startsWith(':')) {
              s = s.substring(1).trimLeft();
            }
            break;
          }
        }
        tips = s;
      }
    }
  }

  return ScreenRecipe(
    name: name == null ? null : fixTypos(name),
    nameConfident: nameConfident,
    description: description == null ? null : fixTypos(description),
    ingredients: [for (final i in ingredients) _finalizeIngredient(i, rules)],
    coverRect: coverRect,
    steps: [
      for (final s in steps)
        ScreenStep(text: fixTypos(s.text), imageRect: s.imageRect, low: s.low),
    ],
    tips: tips == null ? null : fixTypos(tips),
    droppedLines: dropped,
    stepsFallback: stepsFallback,
  );
}

/// OCR 按屏幕宽度断行，一句话常被切成两半。上一行没写完就接上，
/// 只在句末标点处换行，显示出来才像人写的。
String joinBySentence(List<String> lines) => _joinBySentence(lines);

/// 海报式的步骤标题（「加入米饭」）和正文之间一个标点都没有，直接拼就成了
/// 「加入米饭口入米饭、酱油…」，读着像错字。短标题补个冒号分开。
///
/// 不能只看长度：低清图会把一整句话拆成两行（「牛腩冷水下锅焯」+「水，撇掉浮沫…」），
/// 补冒号就成了「牛腩冷水下锅焯：水」，比粘连更糟。海报的标题是单独一档大字，
/// 行高比正文高出一截；同字号的一律当成被切断的句子，原样拼回去。
String _asStepTitle(String rest, OcrLine line, List<OcrLine> rows) {
  if (rest.length > 10) return rest;
  if (RegExp(r'[。！？；：，、.!?;:,]$').hasMatch(rest)) return rest;
  final bodyH = _medianLineHeight(rows);
  if (bodyH <= 0 || line.height < bodyH * 1.15) return rest;
  return rest + '：';
}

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
  // 只看第一个步骤头是不够的：用料区前面可能混进一个假步骤头
  //（C5 的「83综会评分」被当成「83 + 综会评分」），它的位置在用料区上方，
  // 过滤后就一个都不剩，用料区只好一路吃到小贴士，把整段步骤正文当用料收进来。
  // 这里要取「所有步骤头里第一个位于用料区下方的」。
  final candidates = <double>[
    ...stepHeads.map((e) => e.top),
    ?tipsTop,
  ].where((e) => e > afterY).toList()..sort();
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

/// 菜谱正文里没有内容、也不是做法的「步骤」。
///
/// 下厨房的作者会把成品图当成一步来发，图下面只印「成品照」「拍照2」这种字，
/// 有的还只有图上贴纸的文字。真正的短步骤都带动作词（「装盘」「出锅」「收汁」），
/// 靠动作词保下来，不带动作又不到 6 个字的就当这一张只是配图，整步丢掉。
bool _isThinStep(String text) {
  final t = text.trim();
  if (t.isEmpty) return true;
  final han = RegExp(r'[\u4e00-\u9fa5]').allMatches(t).length;
  // 英文菜谱（A8）整段没有汉字，汉字数不能当长度用，直接放行。
  if (han == 0) return false;
  // 带中文句读的就是一句话（C4 的「獴十、备用」只有 4 个字也是个动作），
  // 海报图下的「成品照」这种一个标点都没有。
  if (RegExp(r'[，。！？；：、]').hasMatch(t)) return false;
  return han < 6 && !_hasStepVerb(t);
}

/// 食材名：只要不是乱码（中文占比过低）就收。
/// 段落小标题：认出来的时候意味着「下面换内容了」，本身不是一条用料。
///
/// 1.9.105：真机留档里 B1–B7 六张都把「做法」当成了一条用料（分组还猜成
/// 「主料」），编辑页上就多出一行「做法 ——」。这类词在菜谱正文里只当分隔用，
/// 不会有人真的往里放「做法」这两个字当食材。
/// 1.9.116：补进「原料 / 材料 / 用料清单」这批同义词。
///
/// 1.9.115 的实机留档里，番茄牛腩汤的用料表多出一条「步骤 —— 数量空 —— 克」。
/// 追下去是三个漏洞叠在一起：
///   1. 段落词表只有「做法 / 步骤 / 用料 / 食材」这一批，而截图里写的是
///      「原料」「材料」「用料清单」的版面，词表对不上；
///   2. 第 549 行的跳过条件带 `ingredients.isEmpty`，只在用料区最前面生效，
///      小标题出现在中段就漏成一条用料；
///   3. `_parseAmount` / `_cnAmount` / `_vagueAmount` 三条分支压根不过词表，
///      「步骤 适量」被当成「名字 + 数量」收了进来，下一个「克」再挂上去补单位。
const _sectionWords = {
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
  '原料',
  '材料',
  '用料清单',
  '用料明细',
  '所需材料',
  '食材准备',
  '主材',
  '辅材',
  '佐料',
  '调味品',
  '调料表',
  '配料表',
};

/// 标题词后面常跟的修饰语（1.9.116）。
///
/// 真机留档里的反例：A2 下厨房页脚有「用料换算」，A1 对话页有条「食材预处理」。
/// 这两行都是「标题词 + 流程词」，整体仍然不是一条用料。
/// 但「调料包」「材料包」是实打实的食材，所以不能按 `contains` 一刀切，
/// 只认后接的这几个词。
const _sectionSuffixes = {
  '换算',
  '预处理',
  '处理',
  '明细',
  '清单',
  '准备',
  '说明',
  '表',
  '步骤',
  '做法',
};

/// 整行是不是一个段落 / 分组小标题（1.9.116）。
///
/// 和 [_isJunkName] 分开：这里只回答「这行是不是标题词」，不带长度、
/// 不带中文占比那套过滤。单字用料（「盐」「糖」）走 [_isSingleCharNoise]
/// 的白名单，不能被 [_isJunkName] 的「少于 2 字算噪声」一并干掉，
/// 所以「标题词」这个判断要能单独成立。
///
/// 三张表合起来看：
///   - [_sectionWords]：段落标题（做法 / 步骤 / 原料 / 材料 …）
///   - [_ingredientHeaders]：用料区标题（用料 / 食材 / 配料 / 主料 / 调料 …）
///   - [kIngredientGroupHeaders]：分组标题（辅料 / 腌料 / 酱汁 …）
/// 主体按「整行相等」判；另有一条「标题词 + [_sectionSuffixes] 里的流程词」，
/// 用来说「用料换算」「食材预处理」这种。整行 `contains` 是不行的 ——
/// 「调料包」会跟着一起被误杀。
bool _isSectionWord(String text) {
  final t = text.replaceAll(RegExp(r'[：:（(].*$'), '').trim();
  if (t.isEmpty) return false;
  if (_sectionWords.contains(t)) return true;
  if (_ingredientHeaders.contains(t)) return true;
  if (kIngredientGroupHeaders.contains(t)) return true;
  for (final h in _ingredientHeaders) {
    if (t.length > h.length && t.startsWith(h)) {
      if (_sectionSuffixes.contains(t.substring(h.length))) return true;
    }
  }
  for (final h in _sectionWords) {
    if (t.length > h.length && t.startsWith(h)) {
      if (_sectionSuffixes.contains(t.substring(h.length))) return true;
    }
  }
  return false;
}

/// 只有数量、没有名字的行。它们单独出现时是上一行的「数量列」掉下来了，
/// 不是一条新用料；真机上见过「适量」「少许」被当成用料名。
const _vagueOnly = {'适量', '少许', '少量', '若干', '按口味', '适量即可', '随意'};

bool _isJunkName(String text) {
  final t = text.trim();
  if (t.length < 2) return true;
  if (_isSectionWord(t) || _vagueOnly.contains(t)) return true;
  // 1.9.107：`4片` `3个` `4月` 这种「一位数字 + 至多一个字」的整行，
  // 是用料区右列的数量掉下来了，不是菜名。菜名不会只有一个字
  //（「3杯鸡」三个字符，不在此列）。低清样本里「片」被认成「月」，
  // 靠词表救不回来，只能靠这个形状判据。
  if (RegExp(r'^\d+(?:\.\d+)?[\u4e00-\u9fa5]?$').hasMatch(t)) return true;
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
ScreenIngredient _finalizeIngredient(
  ScreenIngredient i,
  IngredientRuleSet? rules,
) {
  var name = fixTypos(i.name);
  var qty = i.qty;
  var unitIn = i.unit;

  // 1.9.108：数量粘在名字里，`_parseAmount` 就没接住。
  //
  // 真机留档四条：`土豆 2个中等大小`、`番茄 ３`、`料酒 1汤勺（1汤勺为`、
  // `干辣椒 1个（孩子吃我没放)`。共同点是不止有数字，后面还拖着一截
  // 描述或括号备注，所以 `^名字 数量 单位$` 那种整行匹配不上，
  // 整串就留在名字里，编辑页上显示成「料酒 1汤勺（1汤勺为 —— 」。
  //
  // 拆开：数字当数量、紧跟的量词当单位，剩下的尾巴丢掉——那是备注，
  // 不是菜名，菜名里塞个括号只会更难改。
  if (qty == null) {
    final sp = _splitNameQty(name);
    if (sp.$2 != null) {
      name = sp.$1;
      qty = sp.$2;
      // 拆出来的量词优先；拆不出来就留住原来那一格（「番茄 ３」的单位
      // 是别处补出来的「个」，不能被 null 冲掉）。
      unitIn = sp.$3 ?? unitIn;
    }
  }

  final rule = (rules ?? IngredientRuleSet.builtin).lookup(name);

  // 菜谱自己写了分组的最优先，其次是数据库规则，最后才按常识猜。
  final grp = i.group.isNotEmpty
      ? i.group
      : (rule != null && rule.grp.isNotEmpty
            ? rule.grp
            : guessIngredientGroup(name));

  // 命中规则就完全按规则来：规则里的单位是空的，意思就是「这个别补」。
  final blank = unitIn == null || unitIn.trim().isEmpty;
  final String? unit;
  if (rule != null) {
    // 没有数量就不补单位：「料酒」没写量补个「汤匙」只会误导
    final canFill = qty != null;
    unit = blank && canFill && rule.unit.isNotEmpty ? rule.unit : unitIn;
  } else {
    unit = guessIngredientUnit(name, qty, unitIn);
  }
  // 名字尾巴上挂着的「一」「半」，其实是数量。
  final fixed = splitTrailingQuantity(name, unit, qty);
  return ScreenIngredient(
    name: fixed.name,
    qty: fixed.qty,
    unit: unit,
    group: grp,
    // 这里也要带上：重建对象时漏掉 low，前面算出来的低置信标记就白算了。
    //
    // 数量是 0 又带单位（「0克」「00克」）：识别层把首位数字吃掉了，
    // 200 克认成 00 克。值本身没法倒推，只能标出来让用户核对 ——
    // 一篇菜谱里写「0 克」本来就说不通。
    low: i.low || (fixed.qty == 0 && unit != null && unit.trim().isNotEmpty),
  );
}

/// 括号说明里带数字时，整段括号连同后面的字一起截掉。
///
/// C3 的数量列是 `1汤勺（1汤勺为15` —— 换行把「毫升容量的勺)」切到了下一行，
/// 于是 `_parseAmount` 抓到的数量是括号里的 15，不是前面的 1。
/// 只截「括号里含数字」的那种：`盐（少许）` 这种括号本身就是数量说明，不能动。
String _cutBracket(String s) {
  for (final open in const ['（', '(']) {
    final i = s.indexOf(open);
    if (i < 0) continue;
    final tail = s.substring(i + 1);
    if (RegExp(r'[\d０-９]').hasMatch(tail)) return s.substring(0, i).trim();
  }
  return s;
}

/// 括号说明被换行切下来的后半截：`毫升容量的勺)`。
/// 以右括号结尾、自己又没有左括号，就是别人甩下来的尾巴，整行不要。
bool _isBracketTail(String s) {
  if (!RegExp(r'[)）]$').hasMatch(s)) return false;
  return !s.contains('（') && !s.contains('(');
}

/// 把「土豆 2个中等大小」拆成 (土豆, 2, 个)。拆不动就原样返回。
///
/// 只在名字里**同时**有中文前缀、数字、以及至少两个字前缀时才动手，
/// 「3杯鸡」这种数字开头的菜名前缀不足两字，不会被误拆。
///
/// 1.9.111：数字那格补上中文数字。C4 五条调料全是这种写法——
/// `料酒 一勺（喝汤勺)`、`黄豆酱 一大勺（喝汤勺）`、`老抽 半勺（喝汤勺）`，
/// 原来只认阿拉伯数字，整串就留在名字里，编辑页上显示成
/// 「料酒 一勺（喝汤勺) —— 」。
/// 「一」这种单字数字不会被误当菜名开头：「五花肉」「八角」「十三香」
/// 拆不出「两字前缀 + 数字」的形状，前缀长度这道闸挡得住。
(String, double?, String?) _splitNameQty(String name) {
  final t = name.trim();
  if (t.length < 3) return (name, null, null);
  final m = RegExp(
    r'^([\u4e00-\u9fa5][\u4e00-\u9fa5\s]{0,10}?)\s*'
    r'([0-9０-９]+(?:\.[0-9０-９]+)?|[半一二两三四五六七八九十]+)\s*'
    r'([^\s\d]{0,2})',
  ).firstMatch(t);
  if (m == null) return (name, null, null);
  final head = (m.group(1) ?? '').trim();
  if (head.length < 2) return (name, null, null);
  final rawNum = m.group(2) ?? '';
  double? qty;
  if (RegExp(r'[0-9０-９]').hasMatch(rawNum)) {
    final raw = rawNum.replaceAllMapped(
      RegExp(r'[０-９]'),
      (mm) => String.fromCharCode(mm.group(0)!.codeUnitAt(0) - 0xFEE0),
    );
    qty = double.tryParse(raw);
  } else {
    // 「两三片」这种约数取下限，和 `_amountOnly` 那套一致。
    qty = rawNum.isEmpty ? null : _cnDigits[rawNum[0]];
  }
  if (qty == null) return (name, null, null);
  final tail = m.group(3) ?? '';
  // 量词要真的对得上词表，否则「2个中等」里的「个中」会把「中」当单位。
  String? unit;
  for (final w in _nameQtyUnits) {
    if (tail.startsWith(w)) {
      unit = w;
      break;
    }
  }
  return (head, qty, unit);
}

/// 单个汉字只有在白名单里才可能是用料名。
///
/// C4 末尾那条 `脱 —— 按口味调料`：「脱」是「盐」被认崩的，分值 0.5。
/// 这里不按分值判——低清图里真正的「盐」也可能只有 0.7，反而会误伤，
/// 单字用料就那么几个，列出来比猜稳。
const Set<String> _singleCharNames = {
  '盐',
  '糖',
  '油',
  '水',
  '醋',
  '米',
  '姜',
  '葱',
  '蒜',
  '酒',
  '面',
  '粉',
  '蛋',
  '肉',
};

bool _isSingleCharNoise(String name) =>
    name.length == 1 && !_singleCharNames.contains(name);

/// 名字里数量后面可能跟的量词。「汤勺」不在 `_unitWords` 里
/// （那里只有汤匙/大勺/小勺），下厨房的写法常用它，这里补上。
final Set<String> _nameQtyUnits = {
  ..._unitWords.split('|').where((e) => e.isNotEmpty),
  '汤勺',
  '大匙',
  '小匙',
};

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
Rect? _findImageBlock(
  OcrLayout layout,
  double startY,
  double endY,
  List<String> body,
) {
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
/// 这一行长得像「界面」而不是「菜名」。
///
/// 四类：状态栏时钟、短的纯字母数字残留、页面章节标题、含竖线的配方/表格行。
/// 都要求**整行**命中——「09:30 炖个汤」这种带正文的不算，宁可留着让用户改。
bool _looksLikeChrome(String text) {
  final t = text.trim();
  if (t.isEmpty) return true;
  // 状态栏时钟开头：09:30 / 16:05 / 09:30Q6565
  if (RegExp(r'^\d{1,2}\s*[:：]\s*\d{2}').hasMatch(t)) return true;
  // 没有中文的短串（电量、信号、机型残留）。放长串是有意的：
  // 「HowtoMakeShrimp」这种英文菜名丢了空格也还是菜名，不能一并当噪声。
  final hasCn = RegExp(r'[\u4e00-\u9fa5]').hasMatch(t);
  if (!hasCn &&
      t.length <= 8 &&
      RegExp(r'^[A-Za-z0-9\s:：%．.+\-]+$').hasMatch(t)) {
    return true;
  }
  // 章节标题：步骤4 / 用料 / 食材 / 做法 / 小贴士
  const heads = [
    '步骤',
    '用料',
    '食材',
    '做法',
    '小贴士',
    '提示',
    '备注',
    '烹饪步骤',
    '制作步骤',
    '准备材料',
  ];
  for (final h in heads) {
    if (t.startsWith(h)) return true;
  }
  // 配方/表格行：竖线是列分隔，菜名里不会出现
  if (t.contains('|')) return true;

  // 1.9.111：菜名这一栏在 20 张留档里还剩五条脏的，形状一次收掉。
  //   A4 `准备食材②处理食材`（海报两栏分区标题被并成一行）
  //   A6 `韩式食谱`（海报分区标题）
  //   B1–B7 `封面测试图16：9`（合成图的水印标签）
  //   C1 `潮汕妈妈们拿手家常菜之芥.···`（超长标题被 OCR 截断）
  //   A1 `豆包〉`（对话页的发送者残留）
  //
  // 菜名不带圈号、不带宽高比或时间、不带省略号、不以右书名号收尾，
  // 也不会正好是「准备食材/韩式食谱」这类分区词。四条都要求整行命中，
  // `HowtoMakeShrimp` 这种纯英文长串一条都不碰。
  if (RegExp(r'[①-⑳⓪]').hasMatch(t)) return true;
  if (RegExp(r'\d{1,2}\s*[:：]\s*\d{1,2}').hasMatch(t)) return true;
  if (RegExp(r'[·⋯…]{2,}|\.{3,}').hasMatch(t)) return true;
  if (RegExp(r'[〉》」』】]\s*$').hasMatch(t)) return true;
  for (final w in _sectionBannerWords) {
    if (t == w || (t.length <= 6 && t.endsWith(w))) return true;
  }
  return false;
}

/// 海报图上的分区标题。这类词常常单独占一行，没被认成标题时就会顶到
/// 菜名的位置——`准备食材②处理食材` 是左右两栏被合并成一条，
/// `韩式食谱` 是海报顶部的栏目标签。
///
/// 只收「整行等于它」或「短行以它收尾」两种形状：`回锅肉美味做法`
/// 虽然以「做法」结尾，但前面是真正的菜名，不能一起判掉。
const _sectionBannerWords = {
  '准备食材',
  '处理食材',
  '食材准备',
  '备料',
  '主料',
  '辅料',
  '调料',
  '食谱',
  '菜谱',
  '成品',
  '完成',
  '装盘',
  '摆盘',
};

/// 菜名里该出现的烹饪动词和食材字。两处用：
/// `cleanDishName` 打分挑候选、`_crossesWord` 判断截断点会不会劈开一个词。
const _dishWords = [
  '炒',
  '炖',
  '煮',
  '蒸',
  '烧',
  '焖',
  '烤',
  '拌',
  '炸',
  '煎',
  '卤',
  '熬',
  '煲',
  '焗',
  '汤',
  '粥',
  '面',
  '饭',
  '饼',
  '包子',
  '饺子',
  '卷',
  '丝',
  '片',
  '丁',
  '块',
  '羹',
  '鸡',
  '鸭',
  '牛',
  '羊',
  '猪',
  '鱼',
  '虾',
  '蟹',
  '蛋',
  '豆腐',
  '肉',
  '菜',
  '叶',
  '瓜',
  '椒',
  '菇',
  '藕',
  '茄',
  '笋',
  '豆',
  '萝卜',
  '土豆',
  '排骨',
  '土豆丝',
];

/// [s] 里有没有词横跨 [pos]：某个多字词起于 pos 之前、止于 pos 之后。
///
/// 1.9.116：`cleanDishName` 的截断原来只按「最后一个烹饪动词」切，
/// `孜然土豆炒牛肉` 的「炒」在第 4 位，往前留一个字切在 3，
/// 出来是「豆炒牛肉」——「土豆」被劈成两半，比不认菜名更糟。
bool _crossesWord(String s, int pos) {
  for (final w in _dishWords) {
    if (w.length < 2) continue;
    var i = s.indexOf(w);
    while (i >= 0) {
      if (i < pos && pos < i + w.length) return true;
      i = s.indexOf(w, i + 1);
    }
  }
  return false;
}

String? cleanDishName(String? raw) {
  if (raw == null) return null;
  var s = raw.trim();
  if (s.isEmpty) return null;
  s = s.replaceAll(RegExp(r'^[\s\d.、]+'), '');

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
    for (final w in _dishWords) {
      if (cleaned.contains(w)) score += w.length;
    }
    if (score > bestScore) {
      bestScore = score;
      best = cleaned;
    }
  }
  if (best == null || bestScore == 0) return null;

  // 「脆嫩好吃的清炒红薯叶」这种标题：从最后一个烹饪动词往前留一个字截断
  const verbs = [
    '炒',
    '炖',
    '煮',
    '蒸',
    '烧',
    '焖',
    '烤',
    '拌',
    '炸',
    '煎',
    '卤',
    '熬',
    '煲',
    '焗',
  ];
  if (best.length > 6) {
    for (final v in verbs) {
      final idx = best.indexOf(v);
      if (idx > 2 && best.length - idx <= 8) {
        final start = math.max(0, idx - 1);
        // 这一刀会不会劈开一个食材词（「土豆」→「豆」）？会就换下一个动词。
        if (_crossesWord(best, start)) continue;
        final cut = best.substring(start);
        if (cut.length >= 2) return cut;
      }
    }
  }
  return best;
}
