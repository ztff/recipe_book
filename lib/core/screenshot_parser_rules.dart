part of 'screenshot_parser.dart';

/// 解析用的常量与小工具：广告/界面关键词、步骤与用量正则、中文数字表。
///
/// 1.7.51 从 `screenshot_parser.dart`（837 行）拆出来。用 `part` 而不是
/// 单独一个库：这些都是私有符号，分库就互相看不见了，改这里等于没拆干净。
/// 低于这个置信度就认为该行可能认错字。实测整张图正常行都是 1.0，
/// 出问题的「壶」是 0.8，区分度足够。
const double _lowScore = 0.9;

bool _isLowScore(dynamic line) {
  // 合并过的行看 minScore：那一行里有低分块就该提醒，哪怕主碎片很准。
  final s = line.minScore ?? line.score;
  if (s == null || (s as double) >= _lowScore) return false;
  // 短框跑过两次、已经按整句似然比对过，分数低是「两个字各让一点」的正常现象，
  // 再标出来只是噪音（「一壶」就是 0.7 但结果正确）。
  return line.alt == null;
}

/// 广告/推广行的关键词，命中就丢掉。
const List<String> _adKeywords = [
  '广告', '旗舰店', '自营', '京东', '淘宝', '天猫', '拼多多', '抖音',
  '券后', '领券', '优惠券', '包邮', '立即购买', '去看看', '点击', '打开',
  '品牌', '种草', '下单', '折扣', '特价', '限时', '¥', '￥', '赞助',
  // 电商/外卖广告卡片：朴朴超市、30分钟快送、到手价 这类整块文案
  '超市', '快送', '到手价', '快至', '免配送', '抢购', '秒杀',
];

/// 明显是界面元素、不该进菜谱的行。
const List<String> _uiKeywords = [
  '关注', '已关注', '点赞', '收藏', '评论', '综合评分',
  '丢进菜篮子', '菜篮子', '篮子', '加入清单', '去购买',
  // 1.9.116（B15-4）：对话式 App 的底部输入栏和功能按钮。
  //
  // A1 是豆包对话截图，正文正中压着一条底部输入栏，最后一步的尾巴上
  // 粘了一整串：`快速照片动起来打电话发消息或按住说话...()(+)`。
  // 这几块在识别结果里 y 几乎重合，`_mergeRowFragments` 会把它们并成一行，
  // 并完就接在正文后面 —— 步骤正文里凭空多出一段按钮文字。
  //
  // 表里只收「出现在菜谱里就一定是界面」的词。「快速」「分」「展开」这类
  // 单字和常用词一个都不进：「快速翻炒」「腌 30 分钟」「展开成薄片」全是正文。
  '按住说话', '发消息', '照片动起来', 'AI创作', 'AI生成', '打电话',
  '智能创作', '语音输入', '发送消息', '点击展开', '展开全文', '收起全文',
  '查看更多', '查看详情',
];

const List<String> _ingredientHeaders = [
  '用料',
  '食材',
  '配料',
  '原料',
  '材料',
  '主料',
  '调料',
];
const List<String> _tipsHeaders = ['小贴士', '贴士', '提示', '注意事项', 'tips', 'Tips'];

/// 步骤头。
///
/// 1.9.97 之前只认「第1步 / 步骤1」，压测里那张用「1、2、3、」编号的回锅肉海报
/// 八步只认出一步 —— 小红书、公众号、手绘食谱大量用这套编号，所以补四类：
/// `1、` `1.` `（1）` `①`。
///
/// 纯数字编号必须带一条尾巴约束（`(?=[^\s]{8,})`）：后面至少 8 个非空白字符才算步骤头，
/// 否则用料区里「1. 牛腩 500 克」会被当成步骤头，把用料表从中间劈开。
/// 文本框内没有「段落」这个概念，这条长度就是唯一的护栏。
final RegExp _stepHeader = RegExp(
  r'^(?:'
  r'步骤\s*\d+\s*步?'
  r'|第\s*\d+\s*步?'
  // 1.9.111：中文数字。A3 那张详情页只有一条步骤头，写的是
  // `第二步：倒入橄榄油`，认不出来就一个头都没有，整张图退化成一整段。
  r'|第[一二两三四五六七八九十]+\s*步'
  r'|\d{1,2}\s*[、.．,，)）](?=[^\s]{8,})'
  // 1.9.117：行首多出一个标点也要认。A5 第 4 条补检行首序号时，
  // 裁剪框把左边一点残余一起带进来了，识别成 `，4、加入1又1/2大匙红油豆瓣酱`——
  // 编号明明在，却被行首那个逗号挡住，整条又并回上一步。
  r'|[，,、。]\s*\d{1,2}\s*[、.．,，)）](?=[^\s]{8,})'
  r'|[（(]\s*\d{1,2}\s*[)）](?=[^\s]{8,})'
  r'|[①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮⑯⑰⑱⑲⑳]'
  r')',
);
final RegExp _ingredientAmount = RegExp(
  r'^(.+?)\s*(\d+(?:[.٫]\d+)?|[\d.]+\s*[~\-—]\s*[\d.]+)\s*(克|g|G|千克|kg|斤|两|毫升|ml|mL|升|个|只|片|根|棵|把|勺|汤勺|汤匙|茶匙|碗|杯|块|条|瓣|颗|粒|包|袋|瓶|盒|张|朵|撮|小把|大勺|小勺)?$',
);

/// 所有认得的单位。带数量和不带数量的正则都拼这一段，免得改漏。
const String _unitWords =
    '千克|毫升|汤匙|汤勺|茶匙|小把|大勺|小勺|小碗|适量|少许|克|g|G|kg|ml|mL|升|'
    '斤|两|个|只|片|根|棵|把|勺|碗|杯|块|条|瓣|颗|粒|包|袋|瓶|盒|张|朵|撮|'
    '段|壶|盅|碟|罐|扎|筒|铲|盘|层|捏';

final RegExp _amountOnly = RegExp(
  r'^(\d+([~\-—]\d+)?)\s*(' + _unitWords + r')$',
);

/// 做法句里一定会出现的动作词。用料行（「生抽 2 勺」「1. 五花肉 300 克」）不会有，
/// 含了就说明这是步骤而不是用量——1.9.97 之前「加入1又1/2大匙红油豆瓣酱」
/// 被 `_parseAmount` 判成用料行，整条步骤直接丢掉。
/// 只收明确动作，不手「炒」「煮」这类单字，「炒时蔬」也是菜名。
const List<String> _stepVerbs = [
  '加入',
  '放入',
  '倒入',
  '下锅',
  '捞出',
  '捞起',
  '洗净',
  '冲洗',
  '沥干',
  '切片',
  '切块',
  '切丝',
  '切开',
  '剁',
  '拍碎',
  '翻炒',
  '炒至',
  '炒香',
  '煎至',
  '煎到',
  '煎香',
  '炸至',
  '复炸',
  '煮沸',
  '煮至',
  '烧开',
  '烧热',
  '焯水',
  '焯一下',
  '焖',
  '炖',
  '蒸熟',
  '蒸至',
  '拌匀',
  '淋上',
  '撒上',
  '盛出',
  '装盘',
  '装碗',
  '起锅',
  '出锅',
  '翻面',
  '盖盖',
  '转小火',
  '转中火',
  '转大火',
  '关火',
  '调匀',
  '搅匀',
  '收汁',
  '上色',
];

bool _hasStepVerb(String text) {
  for (final v in _stepVerbs) {
    if (text.contains(v)) return true;
  }
  return false;
}

/// 「一段」「半勺」「两大勺」这类中文数量词。
final RegExp _cnAmount = RegExp(
  r'^(.+?)\s*((?:半|一|二|两|三|四|五|六|七|八|九|十|几)?[大中小]?\s*'
          r'(?:' +
      _unitWords +
      r'))$',
);

/// 整行只有数量：「4勺」「一壶」「半勺」「壶」「4」。
/// PaddleOCR 经常把名称和数量拆成两行，这种行要能挂回上一条。
/// 返回 (数量, 单位)，不是数量行返回 null。
(double?, String?)? _qtyOnly(String text) {
  // 「—壶」这种：OCR 把「一」认成了横线
  final t = normalizeCnDash(text.trim());
  if (t.isEmpty) return null;

  final bare = RegExp(r'^(\d+(?:\.\d+)?)$').firstMatch(t);
  if (bare != null) return (double.tryParse(bare.group(1)!), null);

  // 单独一个中文数字：「一」「半」「两」。单位在另一行的话就是这种拆法。
  final cnBare = RegExp(r'^([半一二两三四五六七八九十])$').firstMatch(t);
  if (cnBare != null) return (_cnDigits[cnBare.group(1)!], null);

  final numUnit = RegExp(r'^(\d+(?:\.\d+)?)\s*(' + _unitWords + r')$')
      .firstMatch(t);
  if (numUnit != null) {
    return (double.tryParse(numUnit.group(1)!), numUnit.group(2));
  }

  final cn = RegExp(
    r'^((?:半|一|二|两|三|四|五|六|七|八|九|十|几)?[大中小]?\s*(?:' + _unitWords + r'))$',
  ).firstMatch(t);
  if (cn != null) {
    final split = _splitCnAmount(cn.group(1)!);
    return (split.$1, split.$2.isEmpty ? null : split.$2);
  }
  return null;
}

/// 「任意多少」「按口味调料」这类没法量化的写法。
final RegExp _vagueAmount = RegExp(r'^(.+?)\s*(适量|少许|若干|任意多少|随意|按口味.*|依口味.*)$');

bool _hasAny(String text, List<String> keys) =>
    keys.any((k) => text.contains(k));

/// 行首孤零零一个收尾标点。
///
/// A6 那张两栏海报的 `3、炒香泡菜` 里，顿号被读成了 `）`；
/// `_mergeRowFragments` 把 `3` 和 `炒香泡菜` 并成一行当步骤头之后，
/// 下一行 `）加入泡菜、泡菜汁、` 就整段接在标题后面，出来是
/// 「炒香泡菜：）加入泡菜…」。只剥收尾的半边括号和顿号，
/// 半边的开括号（`（如豆瓣酱放的多`）是正文里的真括号，不能动。
String _stripStrayLead(String t) {
  if (t.isEmpty) return t;
  final m = RegExp(r'^[）)】\]、]+').firstMatch(t);
  if (m == null) return t;
  final rest = t.substring(m.end);
  // 整行只有标点（或剥完只剩一两个字）就不动了，交给 _isPunctuationNoise 判
  return rest.trim().length >= 2 ? rest : t;
}

/// 中文数量词转成数字：「一小把」→ (1, 小把)、「半勺」→ (0.5, 勺)。
/// 「几勺」这种约数返回 (null, 勺)。
const Map<String, double> _cnDigits = {
  '半': 0.5,
  '一': 1,
  '二': 2,
  '两': 2,
  '三': 3,
  '四': 4,
  '五': 5,
  '六': 6,
  '七': 7,
  '八': 8,
  '九': 9,
  '十': 10,
};

(double?, String) _splitCnAmount(String token) {
  final t = token.trim();
  if (t.isEmpty) return (null, t);
  final v = _cnDigits[t[0]];
  if (v == null) return (null, t);
  return (v, t.substring(1).trim());
}

/// 合并/续行之后重建 [OcrLine] 时要把置信度带过去，否则新对象 `score == null`，
/// 下游 `_isLowScore` 一律返回 false，「可能认不准」的标记就失效了。
///
/// 两个分数分开给：
/// - [score] 取最长那块碎片的分数，代表「这一行读得准不准」。截图上的
///   贴纸字常和正文挤在同一视觉行，取最低分会被一块 0.5 的杂字把整行
///   1.0 的正文拖成噪声（C1 第 8 步）。
/// - [minScore] 取行内最低分，代表「这一行里有没有读不准的块」，用料区
///   靠它标「请核对」，不然数量列低清被吞掉了也没人知道。
({double? score, double? minScore, String? alt}) _mergedConfidence(
  Iterable<OcrLine> parts,
) {
  double? minScore;
  double? primary;
  var primaryLen = -1;
  final alts = <String>[];
  for (final p in parts) {
    final s = p.score;
    if (s != null) {
      if (minScore == null || s < minScore) minScore = s;
      final len = p.text.trim().length;
      if (len > primaryLen) {
        primaryLen = len;
        primary = s;
      }
    }
    final a = p.alt;
    if (a != null && a.isNotEmpty) alts.add(a);
  }
  return (
    score: primary,
    minScore: minScore,
    alt: alts.isEmpty ? null : alts.join(' | '),
  );
}
