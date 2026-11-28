import 'package:material_ui/material_ui.dart';

import '../../core/constants.dart';
import '../../core/servings_scale.dart';
import '../../core/units.dart';
import '../../data/db.dart';
import '../../main.dart';

/// 分组标题。清单按「主料/辅料/调料」分开摆，逛超市能少走几趟。
const List<String> _groupNames = [...kIngredientGroups, '其他'];

int _groupIndexOf(String grp) {
  final i = kIngredientGroups.indexOf(grp);
  return i < 0 ? kIngredientGroups.length : i;
}

class ShoppingPage extends StatefulWidget {
  const ShoppingPage({super.key});

  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  /// 勾中的菜，以及「这次按几人份做」。份量默认取菜谱自己的份量，
  /// 改了才记在 [_servings] 里——退出就丢，不改配方。
  final Set<int> _selected = {};
  final Map<int, int> _servings = {};

  /// 同上：流只建一次，避免每次重建都重新订阅 + 重跑查询。
  late final Stream<List<RecipeRow>> _recipes = appDb.watchRecipes();
  late final Stream<List<ShoppingRow>> _shopping = appDb.watchShopping();

  int _targetOf(RecipeRow r) {
    final v = _servings[r.id];
    if (v == null) return r.servings.clamp(kMinServings, kMaxServings);
    return v.clamp(kMinServings, kMaxServings);
  }

  void _bump(RecipeRow r, int delta) {
    final base = r.servings.clamp(kMinServings, kMaxServings);
    final next = _targetOf(r) + delta;
    if (next < kMinServings || next > kMaxServings) return;
    setState(() {
      if (next == base) {
        _servings.remove(r.id);
      } else {
        _servings[r.id] = next;
      }
    });
  }

  void _generate([List<RecipeRow>? recipes]) {
    if (_selected.isEmpty) {
      _snack('先勾几道菜');
      return;
    }
    final all = recipes ?? appDb.allRecipes();
    // 同名同单位合并成一条，数量相加；分组取第一次遇到的那一组。
    final acc = <String, ({String name, double? qty, String? unit, int group})>{};
    for (final r in all) {
      if (!_selected.contains(r.id)) continue;
      final base = r.servings <= 0 ? kMinServings : r.servings;
      final target = _targetOf(r);
      for (final i in appDb.ingredientsOf(r.id)) {
        final name = i.name.trim();
        if (name.isEmpty) continue;
        final unit = (i.unit ?? '').trim();
        final key = name + '|' + unit;
        final qty = scaleQty(i.qty, base, target);
        final old = acc[key];
        if (old == null) {
          acc[key] = (
            name: name,
            qty: qty,
            unit: unit.isEmpty ? null : unit,
            group: _groupIndexOf(i.grp),
          );
        } else if (qty != null) {
          acc[key] = (
            name: old.name,
            qty: (old.qty ?? 0) + qty,
            unit: old.unit,
            group: old.group,
          );
        }
      }
    }
    final items = acc.values.toList()
      ..sort((a, b) {
        final g = a.group.compareTo(b.group);
        return g != 0 ? g : a.name.compareTo(b.name);
      });
    final kept = appDb.replaceShopping(items);
    _snack(kept > 0
        ? '生成 ' + items.length.toString() + ' 条采购项，保住了 ' + kept.toString() + ' 条已买'
        : '生成 ' + items.length.toString() + ' 条采购项');
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _addItem() async {
    final v = await showDialog<_ItemDraft>(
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
    final v = await showDialog<_ItemDraft>(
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('清空整张清单？'),
        content: const Text('清空后要重新勾菜生成。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('清空')),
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
          IconButton(
            tooltip: '清空清单',
            onPressed: _clearAll,
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: StreamBuilder<List<RecipeRow>>(
        stream: _recipes,
        builder: (context, recSnap) {
          final recipes = recSnap.data ?? const <RecipeRow>[];
          return StreamBuilder<List<ShoppingRow>>(
            stream: _shopping,
            builder: (context, shopSnap) {
              final shop = shopSnap.data ?? const <ShoppingRow>[];
              final done = shop.where((s) => s.checked).length;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Row(
                    children: [
                      Text('选几道菜', style: Theme.of(context).textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (recipes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text('还没有菜谱', style: TextStyle(color: scheme.outline)),
                    )
                  else
                    for (final r in recipes) _recipeTile(context, r),
                  const SizedBox(height: 8),
                  const Divider(height: 28),
                  Row(
                    children: [
                      Text('清单', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(width: 8),
                      if (shop.isNotEmpty)
                        Text(done.toString() + ' / ' + shop.length.toString(),
                            style: TextStyle(color: scheme.outline)),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: _addItem,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('加一项'),
                      ),
                    ],
                  ),
                  if (shop.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text('还没有采购项，勾几道菜点「生成清单」',
                            style: TextStyle(color: scheme.outline)),
                      ),
                    )
                  else
                    ..._grouped(context, shop),
                ],
              );
            },
          );
        },
      ),
      // 「生成清单」固定在底部：菜谱一多，它就不会被埋在列表最下面
      bottomNavigationBar: Material(
        color: scheme.surfaceContainerLow,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _selected.isEmpty
                        ? '还没勾菜'
                        : '已选 ' + _selected.length.toString() + ' 道',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                TextButton(
                  onPressed: _selected.isEmpty && _servings.isEmpty
                      ? null
                      : () => setState(() {
                            _selected.clear();
                            _servings.clear();
                          }),
                  child: const Text('清空选择'),
                ),
                const SizedBox(width: 4),
                FilledButton.icon(
                  onPressed: _generate,
                  icon: const Icon(Icons.playlist_add_check),
                  label: const Text('生成清单'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 选菜行：勾选后在右侧出现「几人份」步进，生成清单时按这个比例算。
  Widget _recipeTile(BuildContext context, RecipeRow r) {
    final selected = _selected.contains(r.id);
    final target = _targetOf(r);
    final changed = target != r.servings.clamp(kMinServings, kMaxServings);
    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: selected,
      onChanged: (v) => setState(() {
        if (v == true) {
          _selected.add(r.id);
        } else {
          _selected.remove(r.id);
          _servings.remove(r.id);
        }
      }),
      title: Text(r.name),
      subtitle: Text(
        '菜谱 ' + r.servings.toString() + ' 人份',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      secondary: selected
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  tooltip: '少一人份',
                  onPressed: target > kMinServings ? () => _bump(r, -1) : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text(
                  target.toString() + ' 人份',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: changed
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: changed ? FontWeight.w600 : null,
                      ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  tooltip: '多一人份',
                  onPressed: target < kMaxServings ? () => _bump(r, 1) : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            )
          : null,
    );
  }

  /// 按分组铺开清单，组内按名字排。
  List<Widget> _grouped(BuildContext context, List<ShoppingRow> shop) {
    final scheme = Theme.of(context).colorScheme;
    final out = <Widget>[];
    for (var g = 0; g < _groupNames.length; g++) {
      // 最后一组「其他」兜住所有更大的分组值，免得老数据或手滑写进去的项凭空消失
      final last = g == _groupNames.length - 1;
      final items =
          shop.where((s) => last ? s.sortGroup >= g : s.sortGroup == g).toList();
      if (items.isEmpty) continue;
      final doneAll = items.every((s) => s.checked);
      // 点组标题：这组全勾上（已经全勾就全部取消），一格一格的勾太费劲
      void toggleGroup() {
        final next = !doneAll;
        for (final s in items) {
          if (s.checked != next) appDb.toggleShopping(s.id, next);
        }
      }

      out.add(InkWell(
        onTap: toggleGroup,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
          child: Row(
            children: [
              Text(_groupNames[g],
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(color: scheme.primary)),
              const SizedBox(width: 6),
              Text(
                items.where((s) => s.checked).length.toString() +
                    '/' +
                    items.length.toString(),
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline),
              ),
              if (doneAll) ...[
                const SizedBox(width: 6),
                Icon(Icons.check_circle, size: 14, color: scheme.primary),
              ],
            ],
          ),
        ),
      ));
      for (final s in items) {
        out.add(_itemTile(context, s));
      }
    }
    // 落在未知分组里的（比如手动加的、分组值异常的），统一兜到「其他」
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
    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: s.checked,
      onChanged: (v) => appDb.toggleShopping(s.id, v ?? false),
      title: Text(
        s.name,
        style: s.checked
            ? TextStyle(decoration: TextDecoration.lineThrough, color: scheme.outline)
            : null,
      ),
      subtitle: qty.isEmpty
          ? null
          : Text(qty, style: TextStyle(color: scheme.onSurfaceVariant)),
      secondary: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            tooltip: '改数量',
            onPressed: () => _editItem(s),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            tooltip: '删掉这一项',
            onPressed: () => _deleteItem(s),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

/// 手动加/改一条清单项。
class _ItemDraft {
  _ItemDraft({required this.name, required this.qty, required this.unit, required this.group});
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
  late final TextEditingController _name =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _qty = TextEditingController(
      text: widget.existing?.qty == null ? '' : formatQty(widget.existing!.qty));
  late String _unit = widget.existing?.unit ?? '';
  late int _group = (widget.existing?.sortGroup ?? 0).clamp(0, _groupNames.length - 1);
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
    return AlertDialog(
      title: Text(widget.existing == null ? '加一项' : '改这一项'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: widget.existing == null,
              decoration: const InputDecoration(labelText: '名称', hintText: '比如 垃圾袋'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _qty,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: '数量（可空）'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _unit.isEmpty ? null : _unit,
                    decoration: const InputDecoration(labelText: '单位'),
                    items: [
                      const DropdownMenuItem<String>(value: null, child: Text('不填')),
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
                child: Text(_error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(onPressed: _submit, child: const Text('好')),
      ],
    );
  }
}
