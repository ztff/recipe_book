import 'dart:math' as math;

import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';

/// 虚线描边的空卡（1.9.4）。
///
/// 用途只有一个：**"这里以后会有东西"**。实线卡片在 M3E 里代表"已经成立的内容"，
/// 统计页零记录时那张卡里全是 0，画成实线等于把"空"当成"有"来陈列。
/// 虚线一画，读起来就是"待填"——不抢注意力，也把大片纸面收成了一块。
///
/// 不填底色（连 surfaceContainerLow 都不铺）：一铺浅底就又变成一张卡了。
class DashedPanel extends StatelessWidget {
  const DashedPanel({
    super.key,
    required this.child,
    this.radius = AppRadius.card,
    this.color,
    this.strokeWidth = 2,
    this.padding = const EdgeInsets.symmetric(
      horizontal: AppSpace.xl,
      vertical: AppSpace.xl,
    ),
  });

  final Widget child;
  final double radius;
  final Color? color;

  /// 线的粗细。整页的空卡用 2dp；选菜网格里那种小格子（约 150×92）用 1.5，
  /// 否则 2dp 的短划在窄格里会糊成一圈实线（1.9.45）。
  final double strokeWidth;

  /// 内容到虚线的距离。整页空卡给 24，小格子只能给 6。
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: _DashedBorderPainter(
        color: color ?? scheme.outlineVariant,
        radius: radius,
        // 2dp 线 + 6/5 的虚线段：1080 宽的屏上大约 20 个短划，
        // 像铅笔打的草稿框，不像警告框（警告框是长虚线）。
        strokeWidth: strokeWidth,
        dash: 6,
        gap: 5,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
    required this.dash,
    required this.gap,
  });

  final Color color;
  final double radius;
  final double strokeWidth;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final rrect = RRect.fromRectAndRadius(
      // 线画在框内侧：2dp 的描边如果压在边界上，外侧会被父级的裁剪切掉一半。
      Rect.fromLTWH(
        strokeWidth / 2,
        strokeWidth / 2,
        size.width - strokeWidth,
        size.height - strokeWidth,
      ),
      Radius.circular(radius),
    );
    // 沿着圆角矩形走一圈：先取路径的度量，再按"实线 + 空白"切段。
    // 用 PathMetric 而不是四段直线是因为圆角处要顺滑接上，不能留断口。
    final metrics = Path()..addRRect(rrect);
    for (final metric in metrics.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.strokeWidth != strokeWidth ||
      old.dash != dash ||
      old.gap != gap;
}
