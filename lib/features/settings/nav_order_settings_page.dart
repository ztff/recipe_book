import '../../platform/material_bridge.dart';

import '../../core/app_settings.dart';
import '../../core/design_tokens.dart';
import '../../core/nav_pages.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgets/app_bars.dart';

/// 设置 → 底部导航栏：用上下箭头调四个 tab 的先后。
///
/// 只有 4 个 tab，箭头两步就能到位，也不会和列表滚动抢手势；
/// 改一步就落盘一步，不用再点保存。
class NavOrderSettingsPage extends StatefulWidget {
  const NavOrderSettingsPage({super.key});

  @override
  State<NavOrderSettingsPage> createState() => _NavOrderSettingsPageState();
}

class _NavOrderSettingsPageState extends State<NavOrderSettingsPage> {
  late List<NavPage> _order = List<NavPage>.of(appSettings.value.navOrder);

  void _move(int i, int delta) {
    final j = i + delta;
    if (j < 0 || j >= _order.length) return;
    setState(() {
      final p = _order.removeAt(i);
      _order.insert(j, p);
    });
    updateSettings(
      appSettings.value.copyWith(navOrder: List<NavPage>.of(_order)),
    );
  }

  void _reset() {
    setState(() => _order = List<NavPage>.of(kDefaultNavOrder));
    updateSettings(
      appSettings.value.copyWith(navOrder: List<NavPage>.of(kDefaultNavOrder)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final atDefault = _order.join(',') == kDefaultNavOrder.join(',');
    return Scaffold(
      appBar: appTopBar(context, title: '底部导航栏'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 32),
        children: [
          const AppIntro('调整底部四个入口的先后。手机上从左到右，宽屏从上到下。'),
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Column(
              children: [
                for (var i = 0; i < _order.length; i++) ...[
                  if (i > 0) const M3EDivider(),
                  AppListTile(
                    leading: Icon(navPageIcon(_order[i])),
                    title: Text(navPageLabel(_order[i])),
                    subtitle: Text(navPageHint(_order[i])),
                    // 上移/下移是行内按钮，合并进整行语义就读不到了。
                    keepTrailingSemantics: true,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIconButton(
                          tooltip: '上移',
                          onPressed: i == 0 ? null : () => _move(i, -1),
                          icon: const Icon(Icons.arrow_upward),
                        ),
                        AppIconButton(
                          tooltip: '下移',
                          onPressed: i == _order.length - 1
                              ? null
                              : () => _move(i, 1),
                          icon: const Icon(Icons.arrow_downward),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppOutlinedButton.icon(
            onPressed: atDefault ? null : _reset,
            // 1.9.127（浅色巡检 §18.3）：C4 立的是"禁用态必须当行说明是谁按住的"。
            // 这颗以前在默认顺序时只是变灰，一个字不说，看起来像坏了。
            // 灰态下不再叫"恢复"——那是个已经无事可做的动作名——直接陈述状态，
            // 文案本身就说明了原因；图标同时从"还原"换成"打勾"。
            icon: Icon(atDefault ? Icons.check : Icons.restore),
            // 灰态不再列出顺序：上面四行就是顺序，这里只要说清"为什么点不动"。
            // 带上"（菜谱 · 选菜 · 统计 · 设置）"会多出一行字，135% 下直接被截成省略号
            // ——比原来不解释还显坏。恢复态仍然列出来，因为那时它是在说"将变成什么样"。
            label: Text(
              atDefault
                  ? '已经是默认顺序'
                  : '恢复默认顺序（' +
                        kDefaultNavOrder.map(navPageLabel).join(' · ') +
                        '）',
            ),
          ),
          const SizedBox(height: AppSpace.md),
          const AppNote('改完立刻生效：当前停在哪一页不会变，不会被顺序带着跳走。'),
        ],
      ),
    );
  }
}
