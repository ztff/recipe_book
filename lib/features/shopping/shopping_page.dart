import '../../platform/material_bridge.dart';

import '../../core/constants.dart';
import '../../core/design_tokens.dart';
import '../../core/theme.dart';
import '../../core/units.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../recipes/recipe_detail_page.dart';
import 'random_pick_sheet.dart';
import 'shopping_flow.dart';
import 'shopping_plan.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_fields.dart';
import '../../widgets/app_floating_action_bar.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgets/app_feedback.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_selects.dart';
import '../../widgets/swipe_actions.dart';

/// 分组标题。清单按「主料/辅料/调料」分开摆，逛超市能少走几趟。
const List<String> _groupNames = [...kIngredientGroups, '其他'];

/// 采购清单页（二级）：只管清单。
///
/// 从「选菜」一级页点「生成清单」进来，左上返回就回到选择；
/// 挑菜本身在 [PickTabPage]，这里不再有勾菜的地方。
class ShoppingPage extends StatefulWidget {
  const ShoppingPage({super.key});

  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  /// 流只建一次：写在 build 里每重建一次都会重新订阅 + 重跑查询。
  /// 底栏单独再建一条——库里的 watch 流是单订阅的，同一条流不能同时挂两个
  /// StreamBuilder。
  late final Stream<List<ShoppingRow>> _shopping = appDb.watchShopping();
  late final Stream<List<ShoppingRow>> _shoppingBar = appDb.watchShopping();

  /// 这份清单由哪几道菜算出来的（单订阅，所以单独一条流）。
  late final Stream<List<PlanDish>> _plan = appDb.watchShoppingPlan();

  /// 菜名条默认收着，只占一行；想细看再点开。
  bool _planOpen = true;

  void _backToPick() {
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }

  /// 随机挑几道，挑完直接按菜谱自己的份量生成清单。
  ///
  /// 这里是「整份换掉」：在清单页点骰子就是要重开一单。但替换会连
  /// 手加的项、菜名一起换，所以留一份快照给「撤销」兜底，不做确认弹窗——
  /// 天天点一次的按钮，每次弹窗都会被闭眼点掉，反而更危险。
  Future<void> _roll() async {
    final picked = await showRandomPickSheet(context);
    if (picked == null || picked.isEmpty || !mounted) return;
    final before = appDb.shoppingItems();
    final beforePlan = appDb.shoppingPlan();
    final msg = applyPickedDishes([
      for (final r in picked)
        PickedDish(recipeId: r.id, name: r.name, servings: r.servings),
    ], append: false);
    if (!mounted) return;
    if (msg == null) {
      _snack('这几道菜都还没写用料');
      return;
    }
    _snackWithUndo(msg, () => appDb.restoreShopping(before, beforePlan));
  }

  void _snack(String text) {
    if (!mounted) return;
    appSnack(text, context: context);
  }

  /// 带「撤销」的提示：替换整单这种一步换掉很多东西的操作才需要。
  void _snackWithUndo(String text, VoidCallback onUndo) {
    if (!mounted) return;
    appSnack(
      text,
      context: context,
      duration: const Duration(seconds: 8),
      actionLabel: '撤销',
      onAction: onUndo,
    );
  }

  Future<void> _addItem() async {
    final v = await showAppDialog<_ItemDraft>(
      context: context,
      builder: (_) => const _ItemDialog(),
    );
    if (v == null || v.name.isEmpty) return;
    appDb.addShoppingItem(
      name: v.name,
      qty: v.qty,
      unit: v.unit,
      group: v.group,
    );
  }

  Future<void> _editItem(ShoppingRow s) async {
    final v = await showAppDialog<_ItemDraft>(
      context: context,
      builder: (_) => _ItemDialog(existing: s),
    );
    if (v == null) return;
    appDb.updateShoppingItem(
      s.id,
      name: v.name,
      qty: v.qty,
      clearQty: v.qty == null,
      unit: v.unit,
      group: v.group,
    );
  }

  void _deleteItem(ShoppingRow s) {
    appDb.deleteShoppingItem(s.id);
    appSnack(
      '已删掉 ' + s.name,
      context: context,
      actionLabel: '撤销',
      // 1.8.100：撤销要把「勾了没 / 买了多少」一起放回去。以前只补名字和数量，
      // 已经勾掉的配料撤销回来变成没勾，逛超市会重复买。
      onAction: () => appDb.addShoppingItem(
        name: s.name,
        qty: s.qty,
        unit: s.unit,
        group: s.sortGroup,
        checked: s.checked,
        boughtQty: s.boughtQty,
        // 1.9.113：副标题也得带回来，不然删一条再撤销，另一单位就没了。
        note: s.note,
      ),
    );
  }

  Future<void> _clearAll() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('清空整张清单？'),
        content: const Text('清空后可以重新选菜生成。'),
        actions: [
          AppTextButton(
            // 1.9.113：取消走中性灰，别和实心红的主按钮抢同一个色相。
            muted: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            // 1.9.112：破坏性动作走 error，跟入口卡的红、跟备份页的「清空」
            // 「重置」同一档。确认框里的主按钮不再和「好」长得一样。
            danger: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok == true) appDb.clearShopping();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final floating = floatingActionBarOf(context);
    // 底栏（清单非空时）的高度跟着形态走（1.9.126）。
    // 悬浮 = 上白 8 + 胶囊 68 + 下白 12；贴底 = 上白 8 + 52 + 下白 12。
    return AppBottomBarInset(
      height: AppFloatingActionBar.contentHeightOf(floating: floating),
      child: Scaffold(
        // 1.9.126：浮起来之后清单要能从胶囊下面穿过去（详情页同一处理），
        // 否则最后一行在胶囊上沿被硬切。贴底时不开——那时是一组没有底色
        // 的按钮，穿过去就是压在正文上。
        extendBody: floating,
        appBar: appTopBar(
          context,
          title: '采购清单',
          actions: [
            AppIconButton(
              tooltip: '今天吃什么',
              onPressed: _roll,
              icon: const Icon(Icons.casino_outlined),
            ),
            AppIconButton(
              tooltip: '清空清单',
              onPressed: _clearAll,
              // 1.9.124（批二 U13）：原来是 delete_sweep——一个带扫帚线的方框，
              // 和这一页的勾选框形状太像，得靠猜。换购物车减一：语境对得上，
              // 也不会被读成"删除这一页"。
              icon: const Icon(Icons.remove_shopping_cart_outlined),
            ),
          ],
        ),
        body: StreamBuilder<List<ShoppingRow>>(
          stream: _shopping,
          builder: (context, shopSnap) {
            final shop = shopSnap.data ?? const <ShoppingRow>[];
            if (shop.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.shopping_basket_outlined,
                        size: 52,
                        color: scheme.outline,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '清单是空的',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpace.pair),
                      Text(
                        '挑几道菜，用料会自动合起来按份量算好',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: AppSpace.lg),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppFilledButton.icon(
                            onPressed: _backToPick,
                            icon: const Icon(Icons.add),
                            label: const Text('去选菜'),
                          ),
                          const SizedBox(width: AppSpace.pair),
                          AppOutlinedButton.icon(
                            onPressed: _roll,
                            icon: const Icon(Icons.casino_outlined),
                            label: const Text('今天吃什么'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }
            return ListView(
              // 1.9.127 A3 批二：16 → AppSpace.page，和同层的选菜、首页对齐。
              padding: EdgeInsets.fromLTRB(
                AppSpace.page,
                4,
                AppSpace.page,
                24 + (floating ? AppFloatingActionBar.clearanceOf(context) : 0),
              ),
              children: [_billCard(context, shop)],
            );
          },
        ),
        // 清单空的时候整条底栏收起来：空态里已经有「选菜」「今天吃什么」两个入口，
        // 再压一条「还没有采购项 + 加菜」只是重复。
        bottomNavigationBar: StreamBuilder<List<ShoppingRow>>(
          stream: _shoppingBar,
          builder: (context, snap) {
            final shop = snap.data ?? const <ShoppingRow>[];
            if (shop.isEmpty) return const SizedBox.shrink();
            final done = shop.where((s) => s.checked).length;
            final row = Row(
              children: [
                Expanded(
                  // 1.9.126（U20n）：左边原来是 15 号裸字，右边是实心胶囊，
                  // 一个字块一个色块，读起来像两件不相干的东西漂在一条纸条上。
                  // 加一条 4dp 的细进度条，左边才有"形态"，也把"已买多少"
                  // 从一句话变成一个能一眼扫完的量。
                  child: _BoughtGauge(
                    done: done,
                    total: shop.length,
                    scheme: scheme,
                  ),
                ),
                AppFilledButton.icon(
                  onPressed: _backToPick,
                  icon: const Icon(Icons.add),
                  label: const Text('继续加菜'),
                ),
              ],
            );
            // 1.9.126：这一页是 push 进来的，底下没有主导航胶囊，
            // 所以 §7.33「选菜 / 采购清单不动，再浮就是双层下巴」在那两页
            // 里只有选菜成立——采购清单浮起来不会叠第二层。跟着「悬浮操作条」
            // 开关走，和详情页 / 烹饪模式同一个形态。
            if (floating) return AppFloatingActionBar(child: row);
            return DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: row,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// 「本单」这张卡：一层是本单几道菜，下面是清单。
  ///
  /// 收着只显示「本单 2 道 · 共 6 人份」+ 一行菜名；展开后逐道列菜名
  /// （点一道进菜谱）。清单不跟着收起——它是这一页的主体。
  Widget _billCard(BuildContext context, List<ShoppingRow> shop) {
    final scheme = Theme.of(context).colorScheme;
    return StreamBuilder<List<PlanDish>>(
      stream: _plan,
      builder: (context, snap) {
        final plan = snap.data ?? const <PlanDish>[];
        final total = plan.fold<int>(0, (a, d) => a + d.servings);
        final names = [for (final d in plan) d.name].join(' · ');
        final title = plan.isEmpty
            ? '清单 · ' + shop.length.toString() + ' 条料'
            : '本单 ' +
                  plan.length.toString() +
                  ' 道 · 共 ' +
                  total.toString() +
                  ' 人份';
        return AppCard(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: scheme.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              AppTappable(
                onTap: () => setState(() => _planOpen = !_planOpen),
                semanticLabel: _planOpen ? '收起本单' : '展开本单',
                // 1.9.127（A4 乙）：左右 12/8 → 卡片内边 16/16。
                //
                // 原来右边写 8，是想让「展开 ⌄」的箭头贴近卡边；接着两行也
                // 各写了 8（菜名行的 ›、清单行的「+ 加一项」）。三处一起看才
                // 露出问题：这张卡里手写的行左缘是 12，而它下面那些清单行是
                // `AppListTile`、自带 16 —— 同一张卡里两种左缘，差 4dp。
                // 右边借 8 也没换来什么：箭头本身有 1~2dp 视觉留白，
                // 8+留白比左边 12 还紧，整片内容看着是往右压的。
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.card,
                    10,
                    AppSpace.card,
                    10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.restaurant_menu,
                            size: 16,
                            // 1.9.62：这行是「本单几道菜」的信息头，不是按钮。
                            // 焦糖留给"要你按的那一个"（这里就是右下角的继续加菜）。
                            color: scheme.onSurface,
                          ),
                          const SizedBox(width: AppSpace.pair),
                          Text(
                            title,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(color: scheme.onSurface),
                          ),
                          const Spacer(),
                          Text(
                            _planOpen ? '收起' : '展开',
                            style: TextStyle(
                              fontSize: AppType.caption,
                              height: 1.3,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Icon(
                            _planOpen ? Icons.expand_less : Icons.expand_more,
                            size: 18,
                            color: scheme.outline,
                          ),
                        ],
                      ),
                      if (!_planOpen && plan.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            names,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppType.caption,
                              height: 1.3,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_planOpen) ...[
                for (final d in plan)
                  AppTappable(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => RecipeDetailPage(recipeId: d.recipeId),
                      ),
                    ),
                    // 1.9.114：不传 label（原来传 d.name，行里又排了一遍菜名）。
                    // 1.9.127（A4 乙）：同上面「本单」那行，12/8 → 16/16。
                    //
                    // 这行右侧是「N 人份」+ ›，比上方那行还挤，而左缘还是 12
                    // —— 菜名比清单里的料名往左伸了 4dp，扫下来只有这几行不齐。
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.card,
                        8,
                        AppSpace.card,
                        8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              d.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            d.servings.toString() + ' 人份',
                            style: TextStyle(
                              fontSize: AppType.caption,
                              height: 1.3,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: scheme.outline,
                          ),
                        ],
                      ),
                    ),
                  ),
                // 1.9.127 A7：摘要行（「本单 2 道 · 共 4 人份」）与它下面的
                // 两道菜名是同一条信息的两半，走 titleGap。菜名行自己带行高，
                // 2 在这里不显挤（1212-A6 实拍）。
                if (plan.isNotEmpty)
                  const SizedBox(height: AppSpace.titleGap),
              ],
              // 1.9.112：「收起」只收菜名那几行，清单本身常驻。
              //
              // 原来整块清单（清单 x/y + 加一项 + 三组料）都包在 _planOpen 里，
              // 点一下「收起」，16 条料连同底下的分隔线一起消失，只剩一张
              // 「本单 3 道 · 共 8 人份」的空卡和一屏空白，而底栏还写着
              // 「已买 2/16」——用户的第一反应是数据没了。收起要收的是
              // 「我选了哪几道菜」，不是「我要买什么」。
              const M3EDivider(),
              // 1.9.127（A4 乙）：12/8 → 16/16，并去掉 Row 首位那个 `SizedBox(4)`。
              //
              // 那个 4 是补 12 → 16 的差：写的人知道「清单」该跟卡片内边对齐，
              // 于是左内边 12 再加 4 凑成 16。凑是凑上了，可它是个假的左缘——
              // 谁改内边都得记得还有这 4。现在内边自己就是 16，4 撤掉。
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.card,
                  0,
                  AppSpace.card,
                  6,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text(
                          '清单',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        // 1.9.70：进度只在常驻底栏说一次（「已买 2 / 16」）。
                        // 这里原来又写一遍同样的分数，滑到顶部时同一屏两个
                        // 2 / 16，一个还随滚动消失。
                        const Spacer(),
                        AppTextButton.icon(
                          onPressed: _addItem,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('加一项'),
                          color: scheme.onSurface,
                        ),
                      ],
                    ),
                    ..._grouped(context, shop),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 按分组铺开清单，组内按名字排。
  List<Widget> _grouped(BuildContext context, List<ShoppingRow> shop) {
    final scheme = Theme.of(context).colorScheme;
    final out = <Widget>[];
    for (var g = 0; g < _groupNames.length; g++) {
      // 最后一组「其他」兜住所有更大的分组值，免得老数据或手滑写进去的项凭空消失
      final last = g == _groupNames.length - 1;
      final items = shop
          .where((s) => last ? s.sortGroup >= g : s.sortGroup == g)
          .toList();
      if (items.isEmpty) continue;
      final doneAll = items.every((s) => s.checked);
      // 点组标题：这组全勾上（已经全勾就全部取消），一格一格的勾太费劲
      void toggleGroup() {
        final next = !doneAll;
        appDb.setShoppingChecked([
          for (final s in items)
            if (s.checked != next) s.id,
        ], next);
      }

      // 1.9.124（批三 U16）：组间不画线了。
      //
      // 原方案是「线换 32dp 间距」，但实测算下来扛不住：卡高 671dp、屏内可用
      // 693dp，三处间距 +93dp 会把调料最后一行顶出屏幕，勾个清单要滚。
      // 所以走零成本那条——线去掉、高度一点不动，分组交给组标题：
      // 它自带 12dp 上边距，字色又从 onSurfaceVariant 提到 onSurface
      // （比勾完的条目重一档），1.7.42 那个「勾完一片糊」不会再出现。
      // 「本单 / 清单」之间那条线（上面 430 行）保留：那分的是两个语义块，
      // 不是同类项，删了反而乱。
      out.add(
        AppTappable(
          onTap: toggleGroup,
          borderRadius: BorderRadius.circular(AppRadius.small),
          semanticLabel: doneAll ? '取消勾选整组' : '勾选整组',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
            child: Row(
              children: [
                Text(
                  _groupNames[g],
                  // 1.9.62：组名是分类，不是动作。三组标题一排焦糖时，
                  // 整页的橙色点比按钮还多，反而把「继续加菜」压没了。
                  //
                  // 1.9.124（批三 U16）：组间线删掉之后，组名要自己扛住分组。
                  // 勾完的条目是 onSurfaceVariant，组名不能再同一个色，
                  // 否则又回到 1.7.42 那个「一片糊」。
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: scheme.onSurface),
                ),
                const SizedBox(width: AppSpace.pair),
                Text(
                  items.where((s) => s.checked).length.toString() +
                      '/' +
                      items.length.toString(),
                  style: TextStyle(
                    fontSize: AppType.caption,
                    height: 1.3,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (doneAll) ...[
                  const SizedBox(width: AppSpace.pair),
                  Icon(
                    Icons.check_circle,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
                // 1.9.72：整组可点这件事，原来只有读屏知道。补一个小字动作在行尾，
                // 点它和点整行是同一件事（这行本来就是 AppTappable）。
                const Spacer(),
                Text(
                  // 1.9.126：原来在「全勾 / 取消」之间切。中文里「取消」
                  // 第一遍先读成"取消这个分组"，实际语义是全不选，
                  // 改成「全选 / 全不选」，两态都说得清动作。
                  doneAll ? '全不选' : '全选',
                  style: TextStyle(
                    fontSize: AppType.caption,
                    height: 1.2,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      for (final s in items) {
        out.add(_itemTile(context, s));
      }
    }
    return out;
  }

  Widget _itemTile(BuildContext context, ShoppingRow s) {
    final scheme = Theme.of(context).colorScheme;
    final qty = s.qty == null
        ? (s.unit ?? '')
        : (kVagueUnits.contains(s.unit)
              ? (s.unit ?? '')
              : (formatQtyCoarse(s.qty, s.unit) +
                    (s.unit == null || s.unit!.isEmpty ? '' : ' ' + s.unit!)));
    // 买过但需求量涨了：把「已买多少、还差多少」写出来，
    // 不然一个勾会让人以为这条已经买够了。
    final left = s.stillNeed;
    final leftText = left == null
        ? null
        : '已买 ' +
              formatQtyCoarse(s.boughtQty, s.unit) +
              (s.unit == null || s.unit!.isEmpty ? '' : ' ' + s.unit!) +
              ' · 还差 ' +
              formatQtyCoarse(left, s.unit) +
              (s.unit == null || s.unit!.isEmpty ? '' : ' ' + s.unit!);
    // 勾选框 + 名称 + 份量 + 行尾两个按钮。
    // 1.7.43：份量挪到右边跟名称同一行。之前名称下面再堆两三行小字，
    // M3E 的勾选框是按「标签整体」居中的，字一多勾选框就沉到第二行，
    // 看起来跟名字没对齐。
    void toggle() => appDb.toggleShopping(s.id, !s.checked);
    // 1.8.99：行尾那个「叉」换成左滑——一行本来只有 53 高，勾选框 +
    // 名字 + 份量 + 铅笔 + 叉，右半边挤了四个东西，去掉一个最顺手的
    // 位置就回来了。动作块宽 76、图标收到 18（compact），不至于压住行。
    //
    // 行必须自带不透明底：SwipeActions 把 primaryContainer 铺在整行底下，
    // 卡片有底色挡着，清单行原来只有文字（transparent），底色一铺整行就成
    // 深墨块（1.8.99 模拟器第一次跑就是这样）。
    // 颜色取 cardSurface —— 跟 AppCard / M3ECard filled 的默认底色同一档。
    // 1.8.99 这里写死了 surfaceContainerLowest，深色下比卡片暗两级，
    // 七条深色横带一眼看见（1.8.100 修）。
    return SwipeActions(
      actionWidth: 76,
      radius: 8,
      semanticLabel: '删掉 ' + s.name,
      action: const SwipeActionButton(
        icon: Icons.delete_outline,
        label: '删掉',
        compact: true,
      ),
      onAction: () => _deleteItem(s),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: cardSurface(scheme, Theme.of(context).brightness),
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
        child: AppTappable(
          onTap: toggle,
          borderRadius: BorderRadius.circular(AppRadius.small),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                M3ECheckbox(
                  value: s.checked,
                  onChanged: (_) => toggle(),
                  // 1.9.76：勾上是"这条买了"，属于选中态，按 1.9.61 的规矩走墨，
                  // 不走焦糖——整页最后一块焦糖在这里，跟底部的「添加」按钮抢。
                  // M3E 的勾选框颜色取自 colorScheme.primary，改不了单品，于是用
                  // checkedChild 只换"勾上"那一下的盒子：墨底 + surface 色的勾。
                  checkedChild: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.onSurface,
                      // 4 是这颗 18dp 勾选框的专用值（理由见下面 uncheckedChild
                      // 那段注释），不并入 AppRadius——它不是"档"，是这个尺寸上
                      // 刚好能看出圆、又不像胶囊的值。
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Center(
                      child: Icon(Icons.check, size: 14, color: scheme.surface),
                    ),
                  ),
                  // 批一 U02：未选中态原来是 M3E 的默认画法——18dp 的方框配
                  // 2dp 描边、圆角 2。2 在这个尺寸上肉眼就是直角，于是这一颗
                  // 勾选框成了全站第五档圆角（0），选中态又是自绘的 2，同一样
                  // 东西勾前勾后两个角。两态统一收到 4：和 AppRadius 里最小那
                  // 一档（control 12）不是一回事，它是 18dp 见方的小控件，
                  // 4 是这颗尺寸上能看出"圆"又不至于像胶囊的值。
                  uncheckedChild: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: scheme.onSurfaceVariant,
                        width: 2,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.name,
                        // 1.9.70：以前已勾的行把名字写到 `outline` 上——正是
                        // 1.9.68 那条"outline 只画线、只画图标"要挡的写法，
                        // 深色 135% 下名字几乎消失，可同一行的份量和铅笔还是
                        // 正常灰，一半淡一半亮。现在整行同一个灰，靠删除线 +
                        // 焦糖勾选框说"这条买了"。
                        style: s.checked
                            ? TextStyle(
                                decoration: TextDecoration.lineThrough,
                                color: scheme.onSurfaceVariant,
                              )
                            : null,
                      ),
                      // 1.9.113：同一瓶油在两道菜里单位不同时并成一条，
                      // 另一个单位的量小字挂在名字下面。以前是并排两行
                      // 「食用油 60 毫升」「食用油 3 汤匙」，看着像要买两样。
                      if (s.note != null && s.note!.isNotEmpty)
                        Text(
                          s.note!,
                          style: TextStyle(
                            fontSize: AppType.caption,
                            height: 1.3,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (leftText != null)
                        Text(
                          leftText,
                          style: appTypeEmphasized(M3ETypeRole.labelMedium)
                              .copyWith(color: scheme.tertiary),
                        ),
                    ],
                  ),
                ),
                if (qty.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, right: 2),
                    child: Text(
                      qty,
                      // 1.9.72：份量是这页真正要读的数，原来跟 labelMedium（12）
                      // 走，比组名小两档。收到 13，和页内其他小字同档。
                      style: TextStyle(
                        fontSize: AppType.caption,
                        height: 1.3,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                AppIconButton(
                  dense: true,
                  tooltip: '改数量',
                  onPressed: () => _editItem(s),
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 手动加/改一条清单项。
class _ItemDraft {
  _ItemDraft({
    required this.name,
    required this.qty,
    required this.unit,
    required this.group,
  });
  final String name;
  final double? qty;
  final String? unit;
  final int group;
}

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({this.existing});
  final ShoppingRow? existing;

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _qty = TextEditingController(
    text: widget.existing?.qty == null ? '' : formatQty(widget.existing!.qty),
  );
  late String _unit = widget.existing?.unit ?? '';
  late int _group = (widget.existing?.sortGroup ?? 0).clamp(
    0,
    _groupNames.length - 1,
  );
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '写个名字');
      return;
    }
    final raw = _qty.text.trim();
    double? qty;
    if (raw.isNotEmpty) {
      qty = double.tryParse(raw);
      if (qty == null || qty <= 0) {
        setState(() => _error = '数量得是正数，或者留空');
        return;
      }
    }
    Navigator.pop(
      context,
      _ItemDraft(
        name: name,
        qty: qty,
        unit: _unit.trim().isEmpty ? null : _unit.trim(),
        group: _group,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppAlertDialog(
      title: Text(widget.existing == null ? '加一项' : '改这一项'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTextField(
              controller: _name,
              autofocus: widget.existing == null,
              label: '名称',
              hint: '比如 垃圾袋',
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: AppTextField(
                    controller: _qty,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    label: '数量（可空）',
                  ),
                ),
                const SizedBox(width: AppSpace.pair),
                Expanded(
                  child: AppSelectField<String>(
                    label: '单位',
                    value: _unit,
                    items: [('', '不填'), for (final u in kUnits) (u, u)],
                    onChanged: (v) => setState(() => _unit = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            AppSelectField<int>(
              label: '归到哪一组',
              value: _group,
              items: [
                for (var i = 0; i < _groupNames.length; i++)
                  (i, _groupNames[i]),
              ],
              onChanged: (v) => setState(() => _group = v),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        AppTextButton(
          muted: true,
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        AppFilledButton(onPressed: _submit, child: const Text('好')),
      ],
    );
  }
}

/// 底栏左侧的「已买 4/6 + 细进度条」（1.9.126 · U20n）。
///
/// 三个约束：
/// - **进度不用强调色**。这一条的右边已经是一枚实心强调色按钮，再加一条
///   同色的横线，一屏就有两个"要你按的"，§3 的配额当场破。
/// - **宽度封顶 180**。清单只有两条料时 `Expanded` 会把进度条拉到整行，
///   一条几乎空的槽比裸字更怪；封顶后它和右边按钮之间还留着一段纸。
/// - **高度 4**。再细（2）在 135% 下的低密度屏上会被抗锯齿吃成一条浅灰晕，
///   再粗（6）就抢文字。4 恰好和组标题、发丝线同一个量级。
class _BoughtGauge extends StatelessWidget {
  const _BoughtGauge({
    required this.done,
    required this.total,
    required this.scheme,
  });

  final int done;
  final int total;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final ratio = total <= 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
    // 1.9.126 第二稿：从"字在上、条在下"改成同一行。
    //
    // 竖排时 Column 只有字 + 条两行，居中之后视觉重心比右边那枚 52 高的按钮
    // 低约 9dp，实测条几乎贴着胶囊底圆角。横排之后整组只有一行高，
    // 怎么居中都是对称的，而且"数字 + 条"读起来才是一条仪表，
    // 而不是"一句话 + 一根线"。
    //
    // 条的宽度不再写死 180：字宽随字号变（135% 下「已买 12/30」能到 124dp），
    // 写死的条在窄屏会顶出去。用 Flexible 吃掉剩余宽度，上限仍是 180。
    return Row(
      children: [
        Text(
          // 1.9.82：和组标题上的「2/4」同一个写法，不带空格。
          '已买 ' + done.toString() + '/' + total.toString(),
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(width: AppSpace.sm),
        // Expanded 而不是 Flexible：loose 的 Flexible 里，孩子（一条没有固有宽度的
        // Stack）只量到 90dp 就停，尾端离右边按钮还有 54dp 的空——看上去像
        // "条没画完"。Expanded 直接把它顶到按钮左边，再留 12 的呼吸。
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: AppSpace.md),
            child: SizedBox(
              // 测试用：这一条的几何照这个 key 取（高 4 / 填充比例）。
              key: const ValueKey('bought-gauge'),
              height: 4,
              child: ClipRRect(
                // 2 = 高度 4 的一半（两端是半圆），几何值不是圆角档。
                borderRadius: BorderRadius.circular(2),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: scheme.onSurface.withValues(alpha: 0.10)),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: ratio,
                      child: ColoredBox(
                        // 0.45 是"读得出来、但不是标记"的那一档：和发丝线、
                        // 组标题的 2/4 属于同一层信息，不该压过右边那枚按钮。
                        color: scheme.onSurface.withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
