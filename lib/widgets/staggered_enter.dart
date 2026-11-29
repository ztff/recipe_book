import '../core/motion.dart';
import '../platform/material_bridge.dart';

/// 进场：淡入 + 上移 12dp，只播一次。
///
/// 为什么不用 `AnimatedOpacity` 之类：进场需要"播一次就停"，而隐式动画每次
/// 目标值变化都会重播。这里自己拿一个 controller，跑一遍就完事，之后 parent
/// 再怎么 rebuild 都不会重来——列表往回滚、筛选条件变了，都不能出现
/// "整屏又动一遍"。
///
/// 错峰不用 `Future.delayed` 排队：那样会挂一堆定时器（widget 测试里还会报
/// "pending timer"），而且每个元素各占一个 ticker。这里把延迟折进同一条时间轴：
/// 总时长 = 220ms + index × 40ms，延迟段用一个 [Interval] 占住，到点自然开始。
///
/// [enabled] 只在第一次决定要不要播：调用方（列表页）用它把"首屏前几项"和
/// "之后的所有项"区分开，但它自己在后续 rebuild 里不再改主意。
class StaggeredEnter extends StatefulWidget {
  const StaggeredEnter({
    super.key,
    required this.child,
    this.index = 0,
    this.enabled = true,
  });

  final Widget child;

  /// 第几项，决定延迟（index × 40ms）。
  final int index;

  final bool enabled;

  @override
  State<StaggeredEnter> createState() => _StaggeredEnterState();
}

class _StaggeredEnterState extends State<StaggeredEnter>
    with SingleTickerProviderStateMixin {
  static const Duration _step = Duration(milliseconds: 40);

  late final Duration _delay = _step * widget.index;
  late final Duration _total = AppMotion.enter + _delay;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _total,
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _c,
    curve: Interval(
      (_delay.inMilliseconds / _total.inMilliseconds).clamp(0.0, 0.999),
      1,
      curve: AppMotion.standard,
    ),
  );

  bool _animate = false;
  bool _decided = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_decided) return;
    _decided = true;
    _animate = widget.enabled && AppMotion.enabled(context);
    if (_animate) {
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_animate) return widget.child;
    return AnimatedBuilder(
      animation: _fade,
      child: widget.child,
      builder: (context, child) {
        final double t = _fade.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 12 * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}
