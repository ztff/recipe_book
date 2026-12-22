import '../../platform/material_bridge.dart';

import '../../core/app_settings.dart';
import '../../core/design_tokens.dart';
import '../../core/lan_share.dart';
import '../../data/lan_payload.dart';
import '../../data/db_holder.dart';
import '../settings/data_settings_page.dart';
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

  /// 空态里的「去打开接收」：收掉面板，跳到「数据与备份」并打开接收（1.9.89）。
  ///
  /// 先取到 navigator 再 pop：pop 之后 context 还在，但用 navigator 更稳——
  /// 面板是被 pop 掉的那一层，不能拿它的 context 去 push 新页。
  void _openReceive() {
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(
      MaterialPageRoute(
        builder: (_) => const DataSettingsPage(openLanReceive: true),
      ),
    );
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
            const SizedBox(height: AppSpace.pair),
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
              // 1.9.89：本机接收关着时，空态多一条"反过来发"的出口。
              ValueListenableBuilder<AppSettings>(
                valueListenable: appSettings,
                builder: (context, s, _) => LanEmptyBlock(
                  onRetry: _scan,
                  lanReceive: s.lanReceive,
                  onOpenReceive: s.lanReceive ? null : _openReceive,
                ),
              )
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
        borderRadius: BorderRadius.circular(AppRadius.control),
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

/// 「没找到设备」这一块：四条排查 + 一条"反过来发"的出口（1.9.89）。
///
/// 1.9.59 把「接收附近设备」默认关掉之后，最常见的失败其实**不在这一屏**：
/// 是对方那台没打开接收。以前这里只有四行字，用户读完还得自己去找设置在哪。
///
/// 但直接给一颗"去打开接收"会骗人——打开的是**本机**的接收，本机开了也不会
/// 让对面出现。所以这颗按钮只在"本机接收还关着"时出现，配一行说明写明它是
/// 反向路线：把本机变成接收端，让另一台发过来。本机已经在接收时它不出现，
/// 那句话换成"这台在接收，问题多半在对面"。
class LanEmptyBlock extends StatelessWidget {
  const LanEmptyBlock({
    super.key,
    required this.onRetry,
    required this.lanReceive,
    this.onOpenReceive,
  });

  final VoidCallback onRetry;

  /// 本机是否已经在接收（`appSettings.value.lanReceive`）。
  final bool lanReceive;

  /// 跳去设置里打开接收；为 null 时（本机已开、或调用方不提供）按钮不出现。
  final VoidCallback? onOpenReceive;

  static const List<String> _checks = [
    '两台设备连的是同一个 Wi-Fi（不是手机热点和 Wi-Fi 混着）',
    '对方打开了「设置 → 数据与备份 → 接收附近设备发来的菜谱」',
    '电脑上第一次开启时，Windows 防火墙要点「允许访问」',
    '有些公共 Wi-Fi 会屏蔽设备之间互访，换成家里的路由试试',
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canOpen = onOpenReceive != null && !lanReceive;
    // 三种状态三种话，别让"这台已经在接收"落到一台其实没开的机器上
    final hint = lanReceive
        ? '这台已经在接收，问题多半在对面那台。'
        : canOpen
        ? '实在找不到就反过来：在这台打开接收，让另一台发给你。'
        : '接收开关在「设置 → 数据与备份」里，两边都可以开。';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('没找到设备，检查这几点：'),
          const SizedBox(height: 8),
          Text(
            _checks.map((t) => '· ' + t).join('\n'),
            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5),
          ),
          const SizedBox(height: 12),
          Text(
            hint,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              height: 1.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          // 两枚按钮在 135% 下会挤，用 Wrap 右对齐：放不下就换行，不截字
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (canOpen)
                  // 1.9.114：改中性灰。这颗是"换条路线"的次选，主操作是
                  // 右边那颗实心的「重新找」；以前它吃焦糖字，一颗红字一颗
                  // 实心并排，看着像两个并列主按钮。
                  AppTextButton.icon(
                    onPressed: onOpenReceive,
                    color: scheme.onSurfaceVariant,
                    icon: const Icon(Icons.wifi_tethering, size: 18),
                    label: const Text('去打开接收'),
                  ),
                AppFilledButton.icon(
                  tonal: true,
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('重新找'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
