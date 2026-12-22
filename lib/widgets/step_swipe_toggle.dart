import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../core/design_tokens.dart';
import '../core/motion.dart';
import '../platform/material_bridge.dart';

/// 详情页步骤「左滑打勾 / 再左滑取消」（1.9.137）。
///
/// 为什么不再点按打勾：
/// - 1.9.133 整步可点，1.9.136 为了不和「点配图放大」打架把打勾区缩到
///   「编号 + 正文」，结果真机上能点的地方太小；
/// - 改成整行左滑：手指落点不再讲究，配图自己的点按手势也不受影响
///   （横向拖动手势只有明显横向移动才触发，竖直滚动仍归外层列表）。
///
/// 行为：向左拖过 [threshold]（或快速向左甩）松手 → 触发一次 [onToggle]
/// 并使前景回弹；没拖够或向右甩 → 只回弹不触发。露出层在右侧，按当前
/// 状态显示「打勾」或「取消」。系统开了「减少动态效果」时回弹不做补间。
class StepSwipeToggle extends StatefulWidget {
  const StepSwipeToggle({
    super.key,
    required this.child,
    required this.done,
    required this.onToggle,
  });

  final Widget child;
  final bool done;
  final VoidCallback? onToggle;

  /// 触发打勾所需的最小左滑距离（dp）。
  static const double threshold = 40;

  /// 最多露出的宽度（放得下图标 + 两个字）。
  static const double maxReveal = 72;

  @override
  State<StepSwipeToggle> createState() => _StepSwipeToggleState();
}

class _StepSwipeToggleState extends State<StepSwipeToggle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.state,
  );

  /// 当前左滑量（0 = 原位，正数 = 向左移了多少）。
  double _dx = 0;
  double _from = 0;
  double _to = 0;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      final double t = Curves.easeOutCubic.transform(_c.value);
      setState(() => _dx = _from + (_to - _from) * t);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _settleTo(double target) {
    if (!AppMotion.enabled(context)) {
      _c.stop();
      setState(() => _dx = target);
      return;
    }
    _from = _dx;
    _to = target;
    _c.forward(from: 0);
  }

  void _onDragUpdate(DragUpdateDetails d) {
    _c.stop();
    setState(() {
      _dx = (_dx - d.delta.dx).clamp(0.0, StepSwipeToggle.maxReveal);
    });
  }

  void _onDragEnd(DragEndDetails d) {
    final double v = d.primaryVelocity ?? 0;
    // 快速向左甩（v < -180）也算；否则看是否拖过了阈值。
    final bool hit = v < -180
        ? true
        : v > 180
        ? false
        : _dx >= StepSwipeToggle.threshold;
    _settleTo(0);
    if (hit && widget.onToggle != null) {
      HapticFeedback.selectionClick();
      widget.onToggle!();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onToggle == null) return widget.child;
    final scheme = Theme.of(context).colorScheme;
    final reveal = widget.done
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.undo_rounded, size: 18, color: scheme.onPrimaryContainer),
              const SizedBox(width: 4),
              Text(
                '取消',
                style: TextStyle(
                  fontSize: AppType.label,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ],
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_rounded, size: 18, color: scheme.onPrimaryContainer),
              const SizedBox(width: 4),
              Text(
                '打勾',
                style: TextStyle(
                  fontSize: AppType.label,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ],
          );
    return Semantics(
      // 左滑是手势，读屏滑不出来；同一个动作挂成自定义动作供 TalkBack 菜单选用。
      customSemanticsActions: {
        CustomSemanticsAction(label: widget.done ? '取消这一步打勾' : '这一步做完了'):
            widget.onToggle!,
      },
      child: Stack(
        children: [
          // 只在右侧露出 _dx 宽的一截，前景是透明的正文所以不铺满整行。
          if (_dx > 0)
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: _dx,
              child: ClipRect(
                child: OverflowBox(
                  minWidth: StepSwipeToggle.maxReveal,
                  maxWidth: StepSwipeToggle.maxReveal,
                  alignment: Alignment.centerRight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: ExcludeSemantics(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 14),
                          child: reveal,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(-_dx, 0),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              onHorizontalDragCancel: () => _settleTo(0),
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}