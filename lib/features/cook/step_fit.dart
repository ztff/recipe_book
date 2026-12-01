/// 烹饪页长步骤的字号阶梯（1.9.56）。
///
/// 问题不在"文字被挤出屏幕"——正文一直在 `SingleChildScrollView` 里，滚一下
/// 总能看完。真正的问题在**计时胶囊**：它紧跟在正文后面，正文一长就掉到折叠线
/// 以下，而计时是这一步唯一要动手的东西，藏在屏幕外面等于没有。
///
/// 所以这里做的不是"截断"，是"退档"：同样的意思用更小的字排完，正文和胶囊
/// 一起留在第一屏。退到最小一档还排不下，就交回滚动——那时文字确实太多了，
/// 缩小只会让人看不清。
library;

import 'dart:math' as math;

/// 从大到小的字号档位。最大 28 是原来的固定值，最小 17 约等于正文
/// （[AppType.body15] 的 1.13 倍），再小就不像"做菜时半米外看"的字了。
const List<double> kStepFontLadder = <double>[28, 25, 22, 19, 17];

/// 正文行高倍数，与 `_stepPage` 里 `Text` 的 `height` 必须一致。
const double kStepLineHeight = 1.4;

/// 计时胶囊占的高度：上边距 28 + 本体 48（见 `_timerPill`）。
const double kStepTimerReserve = 28 + 48;

/// 正文块的上下内边距合计（`SingleChildScrollView` padding 24 + 24）。
const double kStepPaddingReserve = 48;

/// 估算一段文字在给定宽度下会排几行。
///
/// 不用 [TextPainter]：这里要在 build 里为多档字号各算一次，真排版太贵；
/// 而且它是纯函数，测试能直接钉住行为。宽度按"中文一字一方、西文半方、
/// 空格半方不到"折算，连续西文当成一个词不拆行——中文菜谱里西文只出现在
/// "10 分钟""200℃"这类短串上，按词处理已经够准。
int estimateStepLines({
  required String text,
  required double width,
  required double fontSize,
}) {
  if (text.isEmpty || width <= 0 || fontSize <= 0) return 0;
  var lines = 1;
  var used = 0.0;
  var i = 0;
  while (i < text.length) {
    final unit = text.codeUnitAt(i);
    if (unit == 0x0A) {
      // 手动换行：一行结束，哪怕这一行还很空
      lines += 1;
      used = 0;
      i += 1;
      continue;
    }
    final len = _tokenLength(text, i);
    final tokenWidth = _tokenWidth(text, i, fontSize);
    if (unit == 0x20 && used == 0) {
      // 行首空格不占宽，否则会白排一行
      i += len;
      continue;
    }
    if (tokenWidth > width) {
      // 一个词本身就比一整行宽：只能按字硬拆，一个字一个字往下排
      var rest = tokenWidth;
      while (rest > 0) {
        if (used + fontSize > width) {
          lines += 1;
          used = 0;
        }
        used += fontSize;
        rest -= fontSize;
      }
      i += len;
      continue;
    }
    if (used + tokenWidth > width) {
      lines += 1;
      used = 0;
    }
    used += tokenWidth;
    i += len;
  }
  return lines;
}

bool _isWordChar(int unit) {
  final isDigit = unit >= 0x30 && unit <= 0x39;
  final isUpper = unit >= 0x41 && unit <= 0x5A;
  final isLower = unit >= 0x61 && unit <= 0x7A;
  // 常见西文符号跟着词走：10:00、200℃ 里的 ℃ 是中文宽度，不在此列
  final isPunct = unit == 0x2E || unit == 0x3A || unit == 0x2F || unit == 0x25;
  return isDigit || isUpper || isLower || isPunct;
}

int _tokenLength(String text, int start) {
  if (!_isWordChar(text.codeUnitAt(start))) return 1;
  var n = 1;
  while (start + n < text.length && _isWordChar(text.codeUnitAt(start + n))) {
    n += 1;
  }
  return n;
}

double _tokenWidth(String text, int start, double fontSize) {
  final unit = text.codeUnitAt(start);
  if (unit == 0x20) return fontSize * 0.3;
  if (!_isWordChar(unit)) return fontSize; // 中文、全角标点：一方
  return _tokenLength(text, start) * fontSize * 0.55;
}

/// 按阶梯挑一个能让"正文 + 预留高度"落进可视区的字号。
///
/// [width] 是正文可用宽度、[height] 是整块可视高度（都已扣掉页面内边距由调用
/// 方处理），[textScale] 是系统字号倍数——135% 时同一档字实际占 1.35 倍，
/// 阶梯必须跟着系统设置走，否则"调大字号"这个用户选择会被这里悄悄抵消。
/// [reservedHeight] 是正文之外必须留在屏幕内的东西：计时胶囊、步骤配图。
double stepFontSizeFor({
  required String text,
  required double width,
  required double height,
  required double textScale,
  double reservedHeight = 0,
  List<double> ladder = kStepFontLadder,
}) {
  final room = height - reservedHeight;
  for (final size in ladder) {
    final lines = estimateStepLines(
      text: text,
      width: width,
      fontSize: size * textScale,
    );
    final needed = lines * size * textScale * kStepLineHeight;
    if (needed <= room) return size;
  }
  return ladder.isEmpty ? kStepFontLadder.last : ladder.last;
}

/// 步骤配图要预留的高度：按 16:9 估（封面就是这条比例），
/// 但最多吃掉可视高度的 45%——图再高也不能把正文挤没。
double stepImageReserve({required double width, required double height}) {
  final byRatio = width * 9 / 16;
  final cap = math.max(height * 0.45, 0.0);
  // 图上还有 20 的底边距
  return math.min(byRatio, cap) + 20;
}
