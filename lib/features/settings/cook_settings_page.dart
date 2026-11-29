import 'package:material_ui/material_ui.dart';

import '../../core/app_settings.dart';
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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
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
                AppSwitchTile(
                  leading: const Icon(Icons.volume_up_outlined),
                  title: const Text('计时到点响提示音'),
                  value: s.timerSound,
                  onChanged: (v) => _apply(s.copyWith(timerSound: v)),
                ),
                AppSwitchTile(
                  leading: const Icon(Icons.vibration),
                  title: const Text('计时到点震动'),
                  subtitle: const Text('手机端生效'),
                  value: s.timerVibrate,
                  onChanged: (v) => _apply(s.copyWith(timerVibrate: v)),
                ),
                AppSwitchTile(
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('到点系统通知'),
                  subtitle: const Text('切到后台或锁屏时也能提醒（Android）'),
                  value: s.timerNotify,
                  onChanged: (v) => _apply(s.copyWith(timerNotify: v)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
