import '../../platform/material_bridge.dart';

import '../../core/constants.dart';
import '../../core/design_tokens.dart';
import '../../core/ingredient_rules.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_fields.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgets/app_bars.dart';
import '../../widgets/app_selects.dart';

/// 识别规则维护：某个食材归主料/辅料/调料，以及没写单位时补什么。
/// 这些在识别完截图后会被自动套用。
class IngredientRulesPage extends StatefulWidget {
  const IngredientRulesPage({super.key});

  @override
  State<IngredientRulesPage> createState() => _IngredientRulesPageState();
}

class _IngredientRulesPageState extends State<IngredientRulesPage> {
  final _search = TextEditingController();
  String _filter = '全部';
  List<IngredientRuleRow> _rows = const [];
  bool _loading = true;

  /// 1.9.126：「水」那一组（水 / 开水 / 清水 / 热水 / 温水 / 凉水 / 冰水 /
  /// 冷水 / 纯净水 / 自来水）默认折起来。以前十条并排躺在列表里，一屏九条
  /// 几乎一模一样，找别的规则得先滚过它们。
  ///
  /// 只在"全部 + 没搜索"时折：搜索时用户找的就是具体某个写法，直接给结果。
  bool _waterOpen = false;

  static const _filters = ['全部', '主料', '辅料', '调料', '自定义'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _load() {
    setState(() {
      _rows = appDb.ingredientRules(keyword: _search.text);
      _loading = false;
    });
  }

  List<IngredientRuleRow> get _visible {
    switch (_filter) {
      case '主料':
      case '辅料':
      case '调料':
        return _rows.where((e) => e.grp == _filter).toList();
      case '自定义':
        return _rows.where((e) => !e.builtin).toList();
      default:
        return _rows;
    }
  }

  Future<void> _edit({IngredientRuleRow? row}) async {
    // 不用手搓 controller：对话框 pop 之后退场动画还在跑，输入框仍会
    // 重建一次，这时候 dispose 会 "used after dispose"；不 dispose 又漏。
    // AppFormField 自己管，值用 onChanged 接住。
    var name = row?.name ?? '';
    var grp = row?.grp ?? '调料';
    var unit = row?.unit ?? '';

    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppAlertDialog(
          title: Text(row == null ? '新增规则' : '编辑规则'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppFormField(
                  initialValue: name,
                  onChanged: (v) => name = v,
                  label: '食材名',
                  hint: '例如 生抽',
                ),
                const SizedBox(height: 16),
                const Text('归到哪一组'),
                const SizedBox(height: AppSpace.pair),
                Wrap(
                  spacing: AppSpace.pair,
                  children: [
                    for (final g in [...kIngredientGroups, '不管'])
                      AppChoiceChip(
                        label: Text(g),
                        selected: (g == '不管' ? '' : g) == grp,
                        onSelected: (_) =>
                            setLocal(() => grp = g == '不管' ? '' : g),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('没写单位时补什么'),
                const SizedBox(height: AppSpace.pair),
                Wrap(
                  spacing: AppSpace.pair,
                  runSpacing: 2,
                  children: [
                    for (final u in ['不管', ...kUnits])
                      AppChoiceChip(
                        label: Text(u),
                        selected: (u == '不管' ? '' : u) == unit,
                        onSelected: (_) =>
                            setLocal(() => unit = u == '不管' ? '' : u),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            if (row != null && !row.builtin)
              AppTextButton(
                onPressed: () {
                  appDb.deleteIngredientRule(row.id);
                  Navigator.of(ctx).pop(false);
                },
                child: Text(
                  '删除',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            AppTextButton(
              muted: true,
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            AppFilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      appDb.saveIngredientRule(
        name: name,
        grp: grp,
        unit: unit,
        enabled: row?.enabled ?? true,
      );
    }
    if (mounted) _load();
  }

  Future<void> _reset() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('恢复内置规则？'),
        content: const Text('你新增和改过的规则都会丢掉，回到出厂状态。'),
        actions: [
          AppTextButton(
            muted: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            // 1.9.113：手改的规则全丢，和「清空」同一档。
            danger: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('恢复'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    appDb.resetIngredientRules();
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: appTopBar(
        context,
        title: '识别规则',
        actions: [
          // 1.9.115：「加一条规则」从右下角 FAB 挪到顶栏。
          // 这页每行右侧都是一个开关，而 FAB 是常驻右下角的——滚到中段时
          // 那颗「+」正压在当前行的开关上（实机截图里「豆瓣酱」「米酒」
          // 两行的开关各被盖掉一半），想开一条得先滚一下。这和 1.9.4 把
          // 「记一道菜」从 FAB 挪进顶栏是同一个判断：列表是主界面，不能让
          // 内容被永久遮一块。
          AppIconButton(
            icon: const Icon(Icons.add),
            tooltip: '加一条规则',
            onPressed: () => _edit(),
          ),
          AppMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            tooltip: '更多',
            items: const [('reset', '恢复内置规则')],
            onSelected: (v) {
              if (v == 'reset') _reset();
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: AppProgress.circular())
          : Column(
              children: [
                Padding(
                  // 1.9.127 A3：这一页原来自己三档——搜索框 12、列表 16、标签行 20。
                  // 批二把三档一起收到 AppSpace.page（20）：搜索框是最上面第一层、
                  // 紧贴左缘，只把它对齐到列表（16）的话，它又比标签行窄一截。
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.page,
                    8,
                    AppSpace.page,
                    0,
                  ),
                  child: AppTextField(
                    controller: _search,
                    hint: '搜食材名',
                    leading: const Icon(Icons.search),
                    onChanged: (_) => _load(),
                  ),
                ),
                // 1.9.124 · U03 收尾：这排原来套着一层 56 宽的 AppEdgeFade。
                // 理由是 135% 字号下「自定义」的最后一笔被屏幕右缘切掉，
                // 渐隐能让读的人理解成"还有更多"而不是"被裁了"。
                //
                // 胶囊左右内边距从 16 收到 12 之后，五枚合计 329dp，一屏放得下
                // （可用 371）、右边距回到 20，前提消失。而渐隐是按"右端 56dp
                // 永远淡出"画的，与滚到哪儿无关——这一排已经不需要滚，它就变成
                // 盖在最后一枚上的一层没来由的白雾。所以整层撤掉，直接给 SizedBox。
                //
                // 编号状态见 `docs/ui-review-1.9.md` §78–§79。
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    // 批一 U03：原来是 12 / 6，135% 字号下最后一枚离屏幕右缘
                    // 只剩 4dp、五枚之间只剩 3dp，读起来像一坨。跟首页标签行
                    // 对齐到 20 / 8——同一套横滑胶囊，两页不该有两套边距。
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.page,
                    ),
                    children: [
                      for (final f in _filters)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: AppChoiceChip(
                            label: Text(f),
                            selected: _filter == f,
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: _visible.isEmpty
                      // 1.9.76：这行原写在 `outline` 上——1.9.68 就定过 outline
                      // 只画线只画图标，135% 深色下这档字几乎读不出来。改成
                      // 1.9.74 那种居中的空态，15 / 13 实色。
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.search_off,
                                  size: 40,
                                  color: scheme.onSurfaceVariant.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                                const SizedBox(height: AppSpace.md),
                                Text(
                                  '没有匹配的规则',
                                  style: TextStyle(
                                    fontSize: AppType.body,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: AppSpace.xs),
                                Text(
                                  '换个词试试，或者点右下角新建一条',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: AppType.caption,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      // 1.9.76：这页是设置里唯一没分组的——二十来行直接摊在
                      // 页面底色上，行与行之间没有线，滚起来糊成一片。放进一张
                      // AppCard，行间补 M3EDivider，跟烹饪模式、外观那几页一致。
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpace.page,
                            4,
                            AppSpace.page,
                            96,
                          ),
                          children: [
                            AppCard(
                              color: scheme.surfaceContainerLow,
                              child: Column(
                                children: [
                                  for (var i = 0; i < _tiles.length; i++) ...[
                                    if (i > 0) const M3EDivider(),
                                    _tiles[i],
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
    );
  }

  /// 这一屏实际要铺的行。「水」那一组在同一条上折起来（1.9.126）。
  List<Widget> get _tiles {
    final list = _visible;
    final canFold = _search.text.trim().isEmpty && _filter == '全部';
    if (!canFold) return [for (final r in list) _ruleTile(r)];

    final water = list.where((e) => kWaterNames.contains(e.name)).toList();
    final out = <Widget>[];
    var waterDone = false;
    for (final r in list) {
      if (kWaterNames.contains(r.name)) {
        if (waterDone) continue;
        waterDone = true;
        if (water.isNotEmpty) out.add(_waterGroup(water));
        continue;
      }
      out.add(_ruleTile(r));
    }
    return out;
  }

  /// 折起来的那一条：一组只有一个开关（整组开 / 整组关）+ 一个展开箭头。
  Widget _waterGroup(List<IngredientRuleRow> rows) {
    final onCount = rows.where((e) => e.enabled).length;
    final allOn = onCount == rows.length;
    return Column(
      children: [
        AppListTile(
          dense: true,
          title: const Text('水'),
          subtitle: Text(
            rows.length.toString() + ' 种写法 · 已开 ' + onCount.toString(),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              M3ESwitch(
                value: allOn,
                onChanged: (v) {
                  for (final r in rows) {
                    appDb.setIngredientRuleEnabled(r.id, v);
                  }
                  _load();
                },
              ),
              const SizedBox(width: 4),
              Icon(
                _waterOpen ? Icons.expand_less : Icons.expand_more,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ),
          onTap: () => setState(() => _waterOpen = !_waterOpen),
        ),
        if (_waterOpen)
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: _ruleTile(r),
            ),
      ],
    );
  }

  Widget _ruleTile(IngredientRuleRow r) {
    final bits = <String>[
      if (r.grp.isNotEmpty) r.grp,
      if (r.unit.isNotEmpty) '默认 ' + r.unit,
    ];
    return AppListTile(
      dense: true,
      title: Text(r.name),
      subtitle: Text(bits.isEmpty ? '不分组，不补单位' : bits.join(' · ')),
      // 行尾是开关、整行又是"进编辑"，两个动作不能并成一个节点。
      keepTrailingSemantics: true,
      trailing: M3ESwitch(
        value: r.enabled,
        onChanged: (v) {
          appDb.setIngredientRuleEnabled(r.id, v);
          _load();
        },
      ),
      onTap: () => _edit(row: r),
    );
  }
}
