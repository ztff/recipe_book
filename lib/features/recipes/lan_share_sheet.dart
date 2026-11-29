import '../../platform/material_bridge.dart';

import '../../core/lan_share.dart';
import '../../data/lan_payload.dart';
import '../../data/db_holder.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 「发给附近设备」面板：找同一 Wi-Fi 下开着接收的本应用，点一下就把这道菜送过去。
Future<void> showLanShareSheet(
  BuildContext context, {
  required int recipeId,
  required String recipeName,
}) {
  return M3EBottomSheet.show<void>(
    context,
    builder: (_) => _LanShareSheet(recipeId: recipeId, recipeName: recipeName),
  );
}

class _LanShareSheet extends StatefulWidget {
  const _LanShareSheet({required this.recipeId, required this.recipeName});

  final int recipeId;
  final String recipeName;

  @override
  State<_LanShareSheet> createState() => _LanShareSheetState();
}

class _LanShareSheetState extends State<_LanShareSheet> {
  bool _scanning = false;
  List<FoundDevice> _devices = const [];
  FoundDevice? _sending;
  String? _sentTo;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _error = null;
      _devices = const [];
    });
    final list = await discoverDevices();
    if (!mounted) return;
    setState(() {
      _scanning = false;
      _devices = list;
    });
  }

  Future<void> _send(FoundDevice d) async {
    final payload = encodeRecipeForShare(appDb, widget.recipeId);
    if (payload == null) {
      setState(() => _error = '这道菜已经不在库里了');
      return;
    }
    setState(() {
      _sending = d;
      _error = null;
    });
    try {
      await sendRecipeTo(d, payload);
      if (!mounted) return;
      setState(() {
        _sending = null;
        _sentTo = d.label;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = null;
        _error = '发送失败：' + e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.wifi_tethering, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('把「' + widget.recipeName + '」发给附近设备',
                      style: Theme.of(context).textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '两台设备连同一个 Wi-Fi，对方在设置里打开「接收分享」就能收到。',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            if (_sentTo != null)
              _DoneBlock(name: _sentTo!)
            else if (_sending != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Row(
                  children: [
                    const SizedBox(
                        width: 18, height: 18, child: AppProgress.circular(size: 18, strokeWidth: 2)),
                    const SizedBox(width: 12),
                    Expanded(child: Text('正在发给 ' + _sending!.label + '…')),
                  ],
                ),
              )
            else if (_scanning)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Row(
                  children: [
                    const SizedBox(
                        width: 18, height: 18, child: AppProgress.circular(size: 18, strokeWidth: 2)),
                    const SizedBox(width: 12),
                    const Expanded(child: Text('正在找附近设备…')),
                  ],
                ),
              )
            else if (_devices.isEmpty)
              _EmptyBlock(onRetry: _scan)
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _devices.length,
                  separatorBuilder: (_, __) => const M3EDivider(),
                  itemBuilder: (context, i) {
                    final d = _devices[i];
                    return AppListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.smartphone, color: scheme.primary),
                      title: Text(d.label),
                      subtitle: Text(d.host),
                      trailing: const Icon(Icons.send_outlined),
                      onTap: () => _send(d),
                    );
                  },
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: scheme.error)),
            ],
            const SizedBox(height: 12),
            if (_sentTo == null && _sending == null && !_scanning && _devices.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: AppTextButton.icon(
                  onPressed: _scan,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重新找'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DoneBlock extends StatelessWidget {
  const _DoneBlock({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text('已发给 ' + name + '，对方会存成一道新菜谱（重名自动加编号）。'),
          ),
        ],
      ),
    );
  }
}

class _EmptyBlock extends StatelessWidget {
  const _EmptyBlock({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('没找到设备，检查这几点：'),
          const SizedBox(height: 8),
          Text(
            '· 两台设备连的是同一个 Wi-Fi（不是手机热点和 Wi-Fi 混着）\n'
            '· 对方打开了「设置 → 数据与备份 → 接收附近设备发来的菜谱」\n'
            '· 电脑上第一次开启时，Windows 防火墙要点「允许访问」\n'
            '· 有些公共 Wi-Fi 会屏蔽设备之间互访，换成家里的路由试试',
            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: AppFilledButton.icon(
              tonal: true,
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('重新找'),
            ),
          ),
        ],
      ),
    );
  }
}
