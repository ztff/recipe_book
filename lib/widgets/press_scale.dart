import '../core/motion.dart';
import '../platform/material_bridge.dart';

/// 给任意"可点"的控件加一层按下反馈：按下去缩一点，松手弹回来。
///
/// 为什么不用 `GestureDetector`：它会进手势竞技场，和按钮自己的
/// `InkWell` / 列表的滚动手势抢事件。这里只用 [Listener] 看原生指针事件，
/// 不声明任何手势，所以按钮还是按钮，滚动还是滚动，只是多了一个"被按下"的
/// 视觉状态。
///
/// 手指按下后开始滑动（超过 [_slop]）就立即复位——否则在列表里滑一下，
/// 那张卡片会一直保持按下的缩小状态，看起来像卡住了。
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.scale = AppMotion.pressScale,
    this.enabled = true,
  });

  final Widget child;

  /// 按下时缩到多少。按钮 0.97，卡片 0.99，胶囊 0.96。
  final double scale;

  /// 不可点的元素（纯展示的胶囊、没有 onPressed 的卡片）传 false。
  final bool enabled;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  /// 滑动超过这个距离就认为用户是在滚列表，不是在按这一项。
  static const double _slop = 12;

  bool _pressed = false;
  Offset? _origin;

  void _onDown(PointerDownEvent event) {
    if (!widget.enabled) return;
    _origin = event.position;
    _apply(true);
  }

  void _onMove(PointerMoveEvent event) {
    final Offset? origin = _origin;
    if (origin == null) return;
    if ((event.position - origin).distance > _slop) _reset();
  }

  void _reset() {
    _origin = null;
    _apply(false);
  }

  void _apply(bool value) {
    if (_pressed == value || !mounted) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final bool animate = widget.enabled && AppMotion.enabled(context);
    return Listener(
      // translucent：壳自己也算命中区，子控件是透明区域时（比如没有底色的
      // 胶囊、纯 Padding 的卡片）同样能收到按下——否则按在空白边上没反应，
      // 手感像"只认字"。
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: (_) => _reset(),
      onPointerCancel: (_) => _reset(),
      child: AnimatedScale(
        scale: animate && _pressed ? widget.scale : 1,
        duration: !animate
            ? Duration.zero
            : (_pressed ? AppMotion.pressIn : AppMotion.pressOut),
        curve: AppMotion.standard,
        child: widget.child,
      ),
    );
  }
}

/// 选中态变化时"弹一下"：1 → 峰值 → 1。
///
/// M3E 的胶囊选中是直接换色，没有过渡，点下去像开关灯。这个包装补的就是
/// 那 190ms：颜色仍然是硬切（组件内部的事），但缩放先顶一下，眼睛会把
/// "变了"和"被按了"连成同一个动作。
///
/// 只在 false → true 时弹；取消选中只做颜色切换，不弹——两边都弹会像拨浪鼓。
class SelectionPop extends StatefulWidget {
  const SelectionPop({
    super.key,
    required this.selected,
    required this.child,
    this.scale = AppMotion.selectionPop,
  });

  final bool selected;
  final Widget child;
  final double scale;

  @override
  State<SelectionPop> createState() => _SelectionPopState();
}

class _SelectionPopState extends State<SelectionPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: AppMotion.state);
    _scale = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: 1, end: widget.scale)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 40,
      ),
      TweenSequenceItem<double>(
        tween: Tween<double>(begin: widget.scale, end: 1)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 60,
      ),
    ]).animate(_controller);
  }

  @override
  void didUpdateWidget(SelectionPop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected && AppMotion.enabled(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}
