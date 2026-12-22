import '../../platform/material_bridge.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../core/app_settings.dart';
import '../../core/design_tokens.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_bars.dart';

/// 烹饪模式：屏幕常亮、计时提示音、震动。
class CookSettingsPage extends StatefulWidget {
  const CookSettingsPage({super.key});

  @override
  State<CookSettingsPage> createState() => _CookSettingsPageState();
}

class _CookSettingsPageState extends State<CookSettingsPage> {
  void _apply(AppSettings next) {
    updateSettings(next);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = appSettings.value;
    return Scaffold(
      appBar: appTopBar(context, title: '烹饪模式'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 32),
        children: [
          AppCard(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: Column(
              children: [
                AppSwitchTile(
                  leading: const Icon(Icons.screen_lock_portrait_outlined),
                  title: const Text('保持屏幕常亮'),
                  subtitle: const Text('做菜时不让屏幕自动熄灭'),
                  value: s.keepAwake,
                  onChanged: (v) => _apply(s.copyWith(keepAwake: v)),
                ),
                // 1.9.78：行间补线，跟外观、数据、识别那几页一致。四行开关
                // 挨在一起又没有线时，读起来是一片浮着的文字，看不出是四件
                // 事（1.9.76 定的规矩：卡片里的行要有分隔线）。
                const M3EDivider(),
                AppSwitchTile(
                  leading: const Icon(Icons.volume_up_outlined),
                  title: const Text('计时到点响提示音'),
                  // 批一 U08：这一行原来只有标题，上面"常亮"和下面"震动""通知"
                  // 都带一句说明，四行里就它短一截，看着像漏写。补的这句照
                  // 原生实现写（TimerAlarm.playSound 走 RingtoneManager 的
                  // TYPE_ALARM + USAGE_ALARM）：响的是闹钟音轨，不是媒体音轨。
                  subtitle: const Text('跟系统闹钟音量'),
                  value: s.timerSound,
                  onChanged: (v) => _apply(s.copyWith(timerSound: v)),
                ),
                const M3EDivider(),
                AppSwitchTile(
                  leading: const Icon(Icons.vibration),
                  title: const Text('计时到点震动'),
                  subtitle: const Text('手机端生效'),
                  value: s.timerVibrate,
                  onChanged: (v) => _apply(s.copyWith(timerVibrate: v)),
                ),
                const M3EDivider(),
                AppSwitchTile(
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('到点系统通知'),
                  // 1.9.78：原来写「切到后台或锁屏时也能提醒（Android）」，
                  // 135% 下折成两行，M3E 把左侧铃铛垂直居中到第二行旁边，
                  // 看着像个项目符号（1.9.75 在调序页踩过同样的坑）。
                  // 这个 App 只有 Android 版，「（Android）」本来也是废话。
                  subtitle: const Text('切到后台或锁屏也能提醒'),
                  value: s.timerNotify,
                  onChanged: (v) => _apply(s.copyWith(timerNotify: v)),
                ),
              ],
            ),
          ),
          // 1.9.127（B4）：这页原来只有一张四行卡，下面 2/3 是空纸——
          // 一屏四行开关底下什么都没有，看起来像页面没加载完，也不回答
          // "这四个开关到底什么时候起作用"。照封面体检页那张判据卡的做法，
          // 补一张"各自管什么时候"：三句话都是从 cook_mode_page 的实际
          // 分支抄的（`_syncWakelock` / `_onTimerDone` / `_scheduleBackgroundAlarms`），
          // 不是文案凑数。
          const SizedBox(height: AppSpace.md),
          _WhenItWorksCard(scheme: Theme.of(context).colorScheme),
        ],
      ),
    );
  }
}

/// 四个开关各自在哪个时机起作用。
class _WhenItWorksCard extends StatelessWidget {
  const _WhenItWorksCard({required this.scheme});

  final ColorScheme scheme;

  static const _items = <(String, String)>[
    ('保持屏幕常亮', '菜谱页和做菜页停留期间，屏幕不自动熄灭'),
    ('响提示音 / 震动', '只在某一步的计时归零时各来一次；两个都关，就只剩计时胶囊扫一道光'),
    ('到点系统通知', 'App 切到后台或被锁屏时由系统替你盯着；这时系统只发通知，声音跟着上面两项'),
  ];

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.card,
          AppSpace.cardY,
          AppSpace.card,
          AppSpace.cardY,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '这四个开关各自管什么时候',
              style: TextStyle(
                fontSize: AppType.label,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            for (var i = 0; i < _items.length; i++) ...[
              if (i != 0) const SizedBox(height: AppSpace.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: _items[i].$1 + '：',
                            style: TextStyle(
                              fontSize: AppType.caption,
                              height: 1.5,
                              color: scheme.onSurface,
                            ),
                          ),
                          TextSpan(
                            text: _items[i].$2,
                            style: TextStyle(
                              fontSize: AppType.caption,
                              height: 1.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
