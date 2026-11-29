import 'package:material_ui/material_ui.dart';

import '../../core/app_settings.dart';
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
    updateSettings(appSettings.value.copyWith(navOrder: List<NavPage>.of(_order)));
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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            '调整底部四个入口的先后。手机上从左到右，宽屏从上到下。',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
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
                          onPressed:
                              i == _order.length - 1 ? null : () => _move(i, 1),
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
            icon: const Icon(Icons.restore),
            // 顺序照 kDefaultNavOrder 拼，将来默认顺序变了这里不会说错话
            label: Text(
              '恢复默认顺序（' +
                  kDefaultNavOrder.map(navPageLabel).join(' · ') +
                  '）',
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '改完立刻生效：当前停在哪一页不会变，不会被顺序带着跳走。',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.outline),
          ),
        ],
      ),
    );
  }
}
