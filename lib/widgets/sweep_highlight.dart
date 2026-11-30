import 'dart:ui' as ui;

import '../core/design_tokens.dart';
import '../core/motion.dart';
import '../platform/material_bridge.dart';

/// 一次性扫光：一道高光从左扫到右，**只播一次**（1.8.93）。
///
/// 来自网页上的「流光边框」，但那版是 4 秒一圈无限循环——循环高光等于在
/// 屏幕上装了个跑马灯，框架里明令不做。这里只保留它"提示一个瞬间"的用法：
/// 计时归零、操作完成这类一次性事件，扫一遍就停。
///
/// 规矩：
/// - 只做一次，`AnimationController` 不 `repeat`；
/// - 系统开了「减少动态效果」就完全不画（`AppMotion.enabled` 为假直接返回子节点）；
/// - 只能包在已经成型的控件外面，不改它的尺寸和布局——扫光是一层透明涂层。
class SweepHighlight extends StatefulWidget {
  const SweepHighlight({
    super.key,
    required this.child,
    this.radius = AppRadius.pill,
    this.color,
    this.duration = const Duration(milliseconds: 600),
  });

  final Widget child;

  /// 裁切圆角，默认按胶囊。
  final double radius;

  /// 高光颜色，默认取主题强调色 38%——实机对过：22% 在浅纸底上几乎看不出，
  /// 38% 是一条能看见但不刺眼的暖光（放慢 5 倍截图核对过）。
  final Color? color;

  final Duration duration;

  @override
  State<SweepHighlight> createState() => _SweepHighlightState();
}

class _SweepHighlightState extends State<SweepHighlight>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;
  bool _enabled = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled = AppMotion.enabled(context);
    if (!_enabled) {
      _c?.dispose();
      _c = null;
      return;
    }
    _c ??= AnimationController(vsync: this, duration: widget.duration)
      ..forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (!_enabled || c == null) return widget.child;
    final color = widget.color ??
        Theme.of(context).colorScheme.primary.withValues(alpha: 0.38);
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.radius),
              child: AnimatedBuilder(
                animation: c,
                builder: (context, _) => CustomPaint(
                  painter: _BeamPainter(
                    t: Curves.easeInOut.transform(c.value),
                    color: color,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BeamPainter extends CustomPainter {
  _BeamPainter({required this.t, required this.color});

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // 光带宽度取控件宽度的 45%，从左边外面进、右边外面出，扫过的距离留一半余量，
    // 看起来像“穿过”而不是“在中间闪一下”。
    final band = size.width * 0.45;
    final left = -band + t * (size.width + band);
    final rect = Rect.fromLTWH(left, 0, band, size.height);
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        rect.centerLeft,
        rect.centerRight,
        [
          color.withValues(alpha: 0),
          color,
          color.withValues(alpha: 0),
        ],
        const [0, 0.5, 1],
      );
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(_BeamPainter old) => old.t != t || old.color != color;
}




