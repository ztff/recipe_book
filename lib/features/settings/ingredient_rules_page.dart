import '../../platform/material_bridge.dart';

import '../../core/constants.dart';
import '../../core/design_tokens.dart';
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
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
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
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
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
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: AppTextField(
                    controller: _search,
                    hint: '搜食材名',
                    leading: const Icon(Icons.search),
                    onChanged: (_) => _load(),
                  ),
                ),
                // 批一 U03：边距从 12 收到 20、间距 6 收到 8 之后左端对齐了首页，
                // 但五枚在 130% 下总宽约 1148px（屏 1080），仍然放不下——「自定义」
                // 一进来就顶在屏幕右缘上，"义"的右半被硬切。横向列表能滚是对的，
                // 切一半读起来像坏了。渐隐带从默认 40 加宽到 56（148px），
                // 让最后一枚在滚到位之前先淡出去，读成"还有更多"而不是"被裁掉"。
                AppEdgeFade(
                  width: 56,
                  child: SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      // 批一 U03：原来是 12 / 6，135% 字号下最后一枚离屏幕右缘
                      // 只剩 4dp、五枚之间只剩 3dp，读起来像一坨。跟首页标签行
                      // 对齐到 20 / 8——同一套横滑胶囊，两页不该有两套边距。
                      padding: const EdgeInsets.symmetric(horizontal: 20),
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
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                          children: [
                            AppCard(
                              color: scheme.surfaceContainerLow,
                              child: Column(
                                children: [
                                  for (var i = 0; i < _visible.length; i++) ...[
                                    if (i > 0) const M3EDivider(),
                                    _ruleTile(_visible[i]),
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

  Widget _ruleTile(IngredientRuleRow r) {
    final bits = <String>[
      if (r.grp.isNotEmpty) r.grp,
      if (r.unit.isNotEmpty) '默认 ' + r.unit,
    ];
    return AppListTile(
      dense: true,
      title: Text(r.name),
      subtitle: Text(bits.isEmpty ? '不分组，不补单位' : bits.join(' · ')),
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
