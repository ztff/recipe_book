import '../platform/material_bridge.dart';

import '../core/motion.dart';

/// 顶栏压痕：列表往下滚、有内容跑到顶栏底下时，正文顶边浮出一条极淡的暗。
///
/// 1.8.96 补的那处"影"。它解决的是一个具体问题：首页/统计/设置都是实色顶栏，
/// 卡片往上滚的时候没有分界，眼睛会把标题和内容看成一整片。
///
/// 三条自己定的规矩：
/// - **纯阴影，不加发丝线**：框架 §10 写着"页面里 0 条分割线"，这条线要真加了
///   就是在自己破自己的规矩；8px 的渐隐已经够看出层次；
/// - **只在滚动发生时出现**：`pixels > 2` 才算，回到顶部就没了，不常驻；
/// - **深色翻成白光**：深色底下墨色压痕等于没画，改成 5% 的暖白，读作"光落在
///   栏的边缘"。
///
/// 挂在 `body` 外层即可，不碰滚动视图本身（`NotificationListener` 只监听不拦）。
class ScrollShade extends StatefulWidget {
  const ScrollShade({super.key, required this.child, this.height = 8});

  final Widget child;

  /// 压痕高度。8 是实机看着"有边但不厚"的值。
  final double height;

  @override
  State<ScrollShade> createState() => _ScrollShadeState();
}

class _ScrollShadeState extends State<ScrollShade> {
  bool _shown = false;

  bool _onScroll(ScrollNotification n) {
    // 只认竖直滚动：页里的横滑条（分类胶囊、多步计时条）也会冒泡到这儿，
    // 但它们没有"滚到顶栏底下"这回事，不画。
    if (n.metrics.axis != Axis.vertical) return false;
    final shown = n.metrics.pixels > 2;
    if (shown != _shown) setState(() => _shown = shown);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFFFF1DC) : scheme.onSurface;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: AnimatedOpacity(
                key: const ValueKey('scroll-shade'),
                opacity: _shown ? 1 : 0,
                duration: AppMotion.enabled(context)
                    ? AppMotion.state
                    : Duration.zero,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        ink.withValues(alpha: dark ? 0.05 : 0.06),
                        ink.withValues(alpha: 0),
                      ],
                    ),
                  ),
                  child: SizedBox(height: widget.height),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
