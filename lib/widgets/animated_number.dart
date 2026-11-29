/// 1.8.5：统计页的数字从 0 滚上去。
///
/// 触发有两条：一是数据变了（刚记完一次做菜回来），二是这一页重新被看见
/// ——四个 tab 常驻在 IndexedStack 里，切走不 dispose，所以要靠
/// [TabVisibility] 判断"用户刚进来"，否则只有冷启动那一次能看见滚动。
///
/// 数据在后台变化时不滚（页面没被看见，滚了也白滚），直接把值更新到位，
/// 下次进来再从 0 滚到新值。
library;

import '../core/motion.dart';
import '../core/tab_visibility.dart';
import '../platform/material_bridge.dart';

class AnimatedNumber extends StatefulWidget {
  const AnimatedNumber({
    super.key,
    required this.value,
    this.decimals = 0,
    this.suffix = '',
    this.style,
  });

  /// null 表示没有数据（比如还没评过分），直接显示占位符，不滚。
  final double? value;
  final int decimals;
  final String suffix;
  final TextStyle? style;

  /// 没有数据时的占位。
  static const String placeholder = '—';

  /// 数字滚动比页面进场慢一点：一眼看清"这是个数"。
  static const Duration duration = Duration(milliseconds: 420);

  @override
  State<AnimatedNumber> createState() => _AnimatedNumberState();
}

class _AnimatedNumberState extends State<AnimatedNumber>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;
  double _from = 0;
  double _to = 0;
  double _shown = 0;
  bool _visible = true;
  bool _animate = true;
  bool _first = true;

  double get _target => widget.value ?? 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate = AppMotion.enabled(context);
    if (!_animate) {
      _c?.dispose();
      _c = null;
      _shown = _from = _to = _target;
      return;
    }
    _c ??= AnimationController(vsync: this, duration: AnimatedNumber.duration);
    final visible = TabVisibility.of(context);
    final cameIn = visible && (!_visible || _first);
    _visible = visible;
    _first = false;
    if (cameIn) {
      _rollFrom(0);
    } else if (!visible) {
      // 没被看见就别在后台跑动画，直接把值落到终点。
      _from = _to = _shown = _target;
      _c!.value = 1;
    } else if (_to != _target) {
      _rollFrom(_shown);
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedNumber old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    final c = _c;
    if (c == null) return;
    if (!_visible) {
      _from = _to = _shown = _target;
      c.value = 1;
      return;
    }
    _rollFrom(_shown);
  }

  void _rollFrom(double from) {    _from = from;
    _to = _target;
    _c!
      ..value = 0
      ..forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  String _fmt(double v) => v.toStringAsFixed(widget.decimals) + widget.suffix;

  @override
  Widget build(BuildContext context) {
    if (widget.value == null) {
      return Text(AnimatedNumber.placeholder, style: widget.style);
    }
    final c = _c;
    if (c == null) return Text(_fmt(_target), style: widget.style);
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final t = AppMotion.standard.transform(c.value);
        _shown = _from + (_to - _from) * t;
        return Text(_fmt(_shown), style: widget.style);
      },
    );
  }
}
