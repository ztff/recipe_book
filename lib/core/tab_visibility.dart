/// 1.8.5：告诉页面"你现在被看见了没有"。
///
/// 四个 tab 都常驻在 [IndexedStack] 里，切走只是不画、并不会 dispose，
/// 所以页面自己没法用 initState 判断"用户刚进来"。这里由外壳在每个 tab
/// 外面套一层，页面深处（比如统计数字）读它就能知道什么时候该放动画。
///
/// 默认 true：不在 tab 结构里的地方（测试、弹层、单独 push 的页面）当成
/// 一直可见，不会因为读不到就永远不动。
library;

import '../platform/material_bridge.dart';

class TabVisibility extends InheritedWidget {
  const TabVisibility({
    super.key,
    required this.visible,
    required super.child,
  });

  final bool visible;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabVisibility>()?.visible ??
      true;

  @override
  bool updateShouldNotify(TabVisibility old) => old.visible != visible;
}
