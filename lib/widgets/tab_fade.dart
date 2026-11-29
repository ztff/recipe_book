/// 1.8.5：换 tab 不再硬切。
///
/// 页面本身还挂在 [IndexedStack] 里（搜索词、已选菜、滚动位置都得留着），
/// 所以只在新页露脸的那 190ms 里给整页做一次淡入 + 上移 6dp。切走的旧页
/// 被 IndexedStack 直接不画，不用管它怎么退——两页同时做淡入淡出反而会
/// 把两个页面的底色叠在一起，闪一下。
library;

import '../core/motion.dart';
import '../platform/material_bridge.dart';

class TabFade extends StatefulWidget {
  const TabFade({super.key, required this.index, required this.child});

  /// 当前选中的下标；值变化即视为"换页"。
  final int index;
  final Widget child;

  @override
  State<TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<TabFade>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;
  bool _animate = true;
  bool _firstBuild = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 「移除动画」下连控制器都不建，树里不会多一层 Opacity。
    // 注意这里绝不能顺手把 _c.value 复位成 1：父级每次 setState 都会重建
    // MediaQuery，didChangeDependencies 跟着跑，而它排在 didUpdateWidget
    // 之后——一复位，换页的淡入起手就被抹平了（实测透明度一直是 1）。
    final on = AppMotion.enabled(context);
    if (!_firstBuild && on == _animate) return;
    _animate = on;
    if (!on) {
      _c?.dispose();
      _c = null;
    } else {
      _c ??= AnimationController(
        vsync: this,
        duration: AppMotion.state,
        value: 1,
      );
    }
    _firstBuild = false;
  }

  @override
  void didUpdateWidget(covariant TabFade old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    final c = _c;
    if (c == null) return;
    c.value = 0;
    c.forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return widget.child;
    return AnimatedBuilder(
      animation: c,
      builder: (context, child) {
        final t = AppMotion.standard.transform(c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 6 * (1 - t)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
