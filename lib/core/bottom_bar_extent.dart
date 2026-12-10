import '../platform/material_bridge.dart';
import 'design_tokens.dart';

/// 浮起底栏实际盖住了多高（逻辑像素，已含系统手势条）。
///
/// 为什么要有这个东西：底栏的高度**不是常量**。`AppSpace.navBarHeight` 取 72
/// 是"理想值"，M3E 的 NavigationBar 按内容算自然高度——135% 字号下
/// 图标 + 间距 + 标签会把它撑到 90 以上。1.9.120 的 `listBottom`(100) 是按 72
/// 估的，字号一大就不够；1.9.121 开了 `extendBody`，内容会真的滑到胶囊底下，
/// 估矮了就直接被压住。
///
/// 所以让主壳把底栏量出来的高度挂在这儿，页面按它留白：
/// 页面自己再算常量，等于把"底栏多高"这件事写两遍，迟早对不上。
class BottomBarExtent extends InheritedWidget {
  const BottomBarExtent({
    super.key,
    required this.height,
    required super.child,
  });

  /// 底栏从顶端到屏幕底的高度（含底部留白与手势条）。
  final double height;

  @override
  bool updateShouldNotify(BottomBarExtent oldWidget) =>
      oldWidget.height != height;
}

/// 底栏盖住的高度。
///
/// 拿不到主壳的测量值时（页面单独 pump、宽屏 rail 布局）退回估算：
/// [AppSpace.navBarInset] + 手势条。这是"没测量的下限"，宁可多留一点也不压内容。
double bottomBarClearanceOf(BuildContext context) {
  final scope = context.dependOnInheritedWidgetOfExactType<BottomBarExtent>();
  if (scope != null && scope.height > 0) return scope.height;
  return AppSpace.navBarInset + AppSpace.gestureBarOf(context);
}

/// 可滚动内容底部要留的高度：底栏实际高度 + 16 的呼吸。
///
/// 1.9.121 起主壳开了 `extendBody`，内容会滑到胶囊后面；这档留白保证
/// 最后一条能完整滚到胶囊上方。原来的 `AppSpace.listBottom` 保留为估算常量。
double listBottomClearanceOf(BuildContext context) =>
    bottomBarClearanceOf(context) + AppSpace.lg;
