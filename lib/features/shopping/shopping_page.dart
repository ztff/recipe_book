import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../../core/units.dart';
import '../../data/db.dart';
import '../../main.dart';
import '../recipes/recipe_detail_page.dart';
import 'random_pick_sheet.dart';
import 'shopping_flow.dart';
import 'shopping_plan.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_fields.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// 带「撤销」的提示：替换整单这种一步换掉很多东西的操作才需要。
  void _snackWithUndo(String text, VoidCallback onUndo) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(label: '撤销', onPressed: onUndo),
        ),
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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已删掉 ' + s.name),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () => appDb.addShoppingItem(
              name: s.name,
              qty: s.qty,
              unit: s.unit,
              group: s.sortGroup,
            ),
          ),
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
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('采购清单'),
        actions: [
          AppIconButton(
            tooltip: '今天吃什么',
            onPressed: _roll,
            icon: const Icon(Icons.casino_outlined),
          ),
          AppIconButton(
            tooltip: '清空清单',
            onPressed: _clearAll,
            icon: const Icon(Icons.delete_sweep_outlined),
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
                    const SizedBox(height: 6),
                    Text(
                      '挑几道菜，用料会自动合起来按份量算好',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppFilledButton.icon(
                          onPressed: _backToPick,
                          icon: const Icon(Icons.add),
                          label: const Text('去选菜'),
                        ),
                        const SizedBox(width: 10),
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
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
          return Material(
            color: scheme.surfaceContainerLow,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '已买 ' +
                            done.toString() +
                            ' / ' +
                            shop.length.toString(),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    AppFilledButton.icon(
                      onPressed: _backToPick,
                      icon: const Icon(Icons.add),
                      label: const Text('继续加菜'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 「本单」这张卡：一层是本单几道菜，下一级才是清单。
  ///
  /// 收着只显示「本单 2 道 · 共 6 人份」+ 一行菜名；展开后先列菜名
  /// （点一道进菜谱），再往下嵌一层清单（清单 x/y + 加一项 + 分组料）。
  Widget _billCard(BuildContext context, List<ShoppingRow> shop) {
    final scheme = Theme.of(context).colorScheme;
    final done = shop.where((s) => s.checked).length;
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
              InkWell(
                onTap: () => setState(() => _planOpen = !_planOpen),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.restaurant_menu,
                            size: 16,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            title,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(color: scheme.primary),
                          ),
                          const Spacer(),
                          Text(
                            _planOpen ? '收起' : '展开',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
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
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_planOpen) ...[
                for (final d in plan)
                  InkWell(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => RecipeDetailPage(recipeId: d.recipeId),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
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
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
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
                if (plan.isNotEmpty) const SizedBox(height: 2),
                const M3EDivider(),
                // 下一级：清单本身，缩进一层挂在「本单」底下
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 8, 6),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 4),
                          Text(
                            '清单',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            done.toString() + ' / ' + shop.length.toString(),
                            style: TextStyle(color: scheme.outline),
                          ),
                          const Spacer(),
                          AppTextButton.icon(
                            onPressed: _addItem,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('加一项'),
                          ),
                        ],
                      ),
                      ..._grouped(context, shop),
                    ],
                  ),
                ),
              ],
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

      out.add(
        InkWell(
          onTap: toggleGroup,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
            child: Row(
              children: [
                Text(
                  _groupNames[g],
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: scheme.primary),
                ),
                const SizedBox(width: 6),
                Text(
                  items.where((s) => s.checked).length.toString() +
                      '/' +
                      items.length.toString(),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.outline),
                ),
                if (doneAll) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.check_circle, size: 14, color: scheme.primary),
                ],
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
    // 勾选框 + 两行文字 + 右侧两个按钮，自己拼一行。
    // 之前这里用的是 Material 的 CheckboxListTile（靠 title 删除线表示"已买"、
    // 副标题两行两色），M3E 的列表项只收一行纯文字，索性换成 M3ECheckbox：
    // 它的 label 也算在点击热区里，点名字就能勾。
    return Row(
      children: [
        Expanded(
          child: M3ECheckbox(
            value: s.checked,
            onChanged: (v) => appDb.toggleShopping(s.id, v ?? false),
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.name,
                    style: s.checked
                        ? TextStyle(
                            decoration: TextDecoration.lineThrough,
                            color: scheme.outline,
                          )
                        : null,
                  ),
                  if (qty.isNotEmpty)
                    Text(
                      qty,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  if (leftText != null)
                    Text(
                      leftText,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.tertiary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        AppIconButton(
          dense: true,
          tooltip: '改数量',
          onPressed: () => _editItem(s),
          icon: const Icon(Icons.edit_outlined),
        ),
        AppIconButton(
          dense: true,
          tooltip: '删掉这一项',
          onPressed: () => _deleteItem(s),
          icon: const Icon(Icons.close),
        ),
      ],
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
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _unit.isEmpty ? null : _unit,
                    decoration: const InputDecoration(labelText: '单位'),
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text('不填'),
                      ),
                      for (final u in kUnits)
                        DropdownMenuItem<String>(value: u, child: Text(u)),
                    ],
                    onChanged: (v) => setState(() => _unit = v ?? ''),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _group,
              decoration: const InputDecoration(labelText: '归到哪一组'),
              items: [
                for (var i = 0; i < _groupNames.length; i++)
                  DropdownMenuItem<int>(value: i, child: Text(_groupNames[i])),
              ],
              onChanged: (v) => setState(() => _group = v ?? 0),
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
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        AppFilledButton(onPressed: _submit, child: const Text('好')),
      ],
    );
  }
}
