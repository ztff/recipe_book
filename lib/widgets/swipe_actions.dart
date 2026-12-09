import 'package:flutter/semantics.dart';

import '../core/design_tokens.dart';
import '../core/motion.dart';
import '../platform/material_bridge.dart';
import 'app_controls.dart';

/// 列表卡片左滑露出一个操作（1.8.94）。
///
/// 为什么自己写、不用现成的：
/// - `flutter_slidable`（2.9k★）最省事，但它把 Material 的 action pane 一起
///   拖进树里，这个项目的页面层是严禁直接引 Material 的（守卫测试管着）；
/// - `M3ECard` 自带 reveal，但露出宽度写死 80、左右各留 24 内边距，真正能点
///   的只有中间 32px 一个图标，还要自己接容器变换那套逻辑。
///
/// 所以这里只保留滑动需要的三件事：拖、吸附、点。手势只吃水平方向，
/// 竖直手势仍然交给外层的列表，滚动不会被抢。
class SwipeActions extends StatefulWidget {
  const SwipeActions({
    super.key,
    required this.child,
    required this.actionWidth,
    required this.action,
    required this.onAction,
    this.semanticLabel,
    this.radius = AppRadius.card,
  });

  final Widget child;

  /// 露出来的宽度。96 刚好放「图标 + 四个字」，再宽手指要划很久。
  final double actionWidth;

  /// 露出来的那块内容，整块（[actionWidth] × 卡片高）都可点。
  final Widget action;

  final VoidCallback onAction;

  /// 读屏用：「删掉 牛腩」。
  ///
  /// 1.9.112 起它是挂在卡片上的**自定义动作**标签（TalkBack 操作菜单里的
  /// 那一行），不再是铺满整行的独立按钮。
  final String? semanticLabel;

  /// 和卡片的圆角对齐，否则滑动时角上会露出直角。
  final double radius;

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: AppMotion.state,
  );

  /// 当前的横向位移（0 = 合上，-actionWidth = 全开）。
  double _dx = 0;
  double _from = 0;
  double _to = 0;

  bool get _open => _dx <= -1;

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
    // 系统开了「减少动态效果」就一步到位，不做补间。
    if (!AppMotion.enabled(context)) {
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
      _dx = (_dx + d.delta.dx).clamp(-widget.actionWidth, 0.0);
    });
  }

  void _onDragEnd(DragEndDetails d) {
    final double v = d.primaryVelocity ?? 0;
    // 甩得够快就听方向的，否则看是否过半。
    final bool open = v < -180
        ? true
        : v > 180
        ? false
        : _dx < -widget.actionWidth / 2;
    _settleTo(open ? -widget.actionWidth : 0);
  }

  void _run() {
    _settleTo(0);
    widget.onAction();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      // MergeSemantics 把「行内容」和「删除动作」并成**一个**语义节点：
      // 读屏停在行上念菜名和份量，删除在「操作」菜单里，不再是两个重合的
      // 焦点（1.9.112 之前第一个焦点就是「删掉 牛腩」，双击真删）。
      child: MergeSemantics(
        child: Stack(
          children: [
            // 底层：整块 primaryContainer（这套色板里是深墨底 + 米白字），
            // 露出来的那一截就是按钮本身，不是叠在上面的小方块。
            //
            // 1.9.112：这一层不参与语义。它 Positioned.fill 铺满整行，标了
            // button 之后读屏会把它当成行的第一个焦点——念「删掉 牛腩」，
            // 双击就真的删了，而视觉用户得先左滑才看得见这个按钮。删除动作
            // 改挂在上面那层的 customSemanticsActions 里（见下）。
            Positioned.fill(
              child: ExcludeSemantics(
                child: AppTappable(
                  onTap: _run,
                  borderRadius: BorderRadius.circular(widget.radius),
                  child: ColoredBox(
                    color: scheme.primaryContainer,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        width: widget.actionWidth,
                        child: Center(child: widget.action),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // 上层：卡片本体，横向平移。合上时点它走卡片自己的 onTap；
            // 开着时点它先收起，不至于误进详情页。
            Semantics(
              // 左滑是手势，读屏滑不出来；把同一个动作作为自定义动作挂到卡片
              // 节点上，TalkBack 的「操作」菜单里就能选到「删掉 X」。
              customSemanticsActions: widget.semanticLabel == null
                  ? null
                  : {
                      CustomSemanticsAction(label: widget.semanticLabel!):
                          widget.onAction,
                    },
              child: Transform.translate(
                key: const ValueKey('swipe-foreground'),
                offset: Offset(_dx, 0),
                child: GestureDetector(
                  onHorizontalDragUpdate: _onDragUpdate,
                  onHorizontalDragEnd: _onDragEnd,
                  onHorizontalDragCancel: () => _settleTo(0),
                  child: _open
                      // 开着的时候把卡片本体挡掉：点击只用来收起，绝不能穿透到
                      // 卡片自己的 onTap（否则一划完手一松就进了详情页）。
                      // 用 IgnorePointer 而不是嵌套 GestureDetector——手势竞技场里
                      // 永远是最内层赢，套在外面根本收不到这一下。
                      ? GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _settleTo(0),
                          child: IgnorePointer(child: widget.child),
                        )
                      : widget.child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 露出来的那块：上面一个图标、下面一行小字，这是整块按钮的"内容"。
///
/// 配色只用 `onPrimaryContainer`：底色由 [SwipeActions] 统一铺
/// `primaryContainer`，这一层不再带自己的底，换底色只改一处。
class SwipeActionButton extends StatelessWidget {
  const SwipeActionButton({
    super.key,
    required this.icon,
    required this.label,
    this.compact = false,
  });

  final IconData icon;
  final String label;

  /// 行高只有 56 的时候用：图标收到 18、间距收到 3，
  /// 整块仍按行高铺满，不会顶出去（1.8.99 清单行）。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: compact ? 18 : 24, color: scheme.onPrimaryContainer),
        SizedBox(height: compact ? 3 : 6),
        Text(
          label,
          style: TextStyle(
            fontSize: AppType.label,
            height: 1.2,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.2,
            color: scheme.onPrimaryContainer,
          ),
        ),
      ],
    );
  }
}
