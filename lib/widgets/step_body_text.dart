import 'dart:math' as math;

import '../core/step_text.dart';
import '../platform/material_bridge.dart';

/// 步骤正文（1.9.135）：保留导入原文的空白与换行，同时把作者手工
/// 「正文 + 一长串空格 + 【标签】」的排版行按原版意图渲染——正文占满整宽
/// 自然折行，标签贴在最后一行右端；最后一行放不下时标签另起一行靠右，
/// 绝不在标签中间折断。编辑页 / 详情页 / 做菜页共用同一份原文和同一套规则。
///
/// 没有任何标签行时直接返回一个 `Text`（保持原有查找文本 / 排版行为）。
class StepBodyText extends StatelessWidget {
  const StepBodyText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final anyTag = lines.any((l) => splitStepTagLine(l) != null);
    if (!anyTag) return Text(text, style: style);
    final lineHeight =
        (style.height ?? 1.2) * MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines)
          if (line.isEmpty)
            SizedBox(height: lineHeight)
          else if (splitStepTagLine(line) case final split?)
            _StepTagLine(
              key: ValueKey('step-tag:' + split.tag),
              main: split.main,
              tag: split.tag,
              style: style,
            )
          else
            Text(line, style: style),
      ],
    );
  }
}

class _StepTagLine extends StatelessWidget {
  const _StepTagLine({
    super.key,
    required this.main,
    required this.tag,
    required this.style,
  });

  final String main;
  final String tag;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final maxW = box.maxWidth;
        final tagPainter = TextPainter(
          text: TextSpan(text: tag, style: style),
          textDirection: textDirection,
          textScaler: textScaler,
          maxLines: 1,
        )..layout();
        final mainPainter = TextPainter(
          text: TextSpan(text: main, style: style),
          textDirection: textDirection,
          textScaler: textScaler,
        )..layout(maxWidth: maxW);
        final metrics = mainPainter.computeLineMetrics();
        final lastW = metrics.isEmpty ? 0.0 : metrics.last.width;
        final fs = textScaler.scale(style.fontSize ?? 14);
        // 标签与正文之间至少留 0.75 个字宽，挤不下就另起一行，不叠字。
        final gap = fs * 0.75;
        final fits = lastW + gap + tagPainter.width <= maxW;
        if (fits) {
          final h = math.max(mainPainter.height, metrics.isEmpty ? 0.0 : metrics.last.ascent + metrics.last.descent);
          return SizedBox(
            height: h,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Text(main, style: style),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Text(tag, style: style),
                ),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(main, style: style),
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.centerRight,
              child: Text(tag, style: style),
            ),
          ],
        );
      },
    );
  }
}