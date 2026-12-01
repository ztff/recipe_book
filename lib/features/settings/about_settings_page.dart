import '../../platform/material_bridge.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/paths.dart';
import '../../core/update_checker.dart';
import '../../data/db_holder.dart';
import 'settings_common.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_bars.dart';

/// 关于：版本、获取更新、离线说明、数据路径。
class AboutSettingsPage extends StatefulWidget {
  const AboutSettingsPage({super.key});

  @override
  State<AboutSettingsPage> createState() => _AboutSettingsPageState();
}

class _AboutSettingsPageState extends State<AboutSettingsPage> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = info.version);
    } catch (_) {
      // 读不到版本号不影响其他功能
    }
  }

  /// 应用自己不发网络请求：只是把发布页交给系统浏览器。
  Future<void> _openRelease() async {
    final ok = await openReleasePage();
    if (!mounted) return;
    if (ok) {
      showSnack(context, '已打开更新页面，看看有没有新版本');
    } else {
      showSnack(context, '打不开浏览器，手动访问 ' + kReleasePage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: appTopBar(context, title: '关于'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _version.isEmpty ? '我的食谱' : '我的食谱 v' + _version,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      AppTextButton(
                        onPressed: _openRelease,
                        child: const Text('获取更新'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '完全离线：不联网、无账号、无上传。所有菜谱、照片与记录都只保存在这台设备上。'
                    '「获取更新」只是交给浏览器打开发布页，应用自己不联网。',
                    style: TextStyle(color: scheme.onSurfaceVariant, height: 1.45),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '本项目代码由 AI 辅助编写，以 MIT 协议开源。',
                    style: TextStyle(color: scheme.onSurfaceVariant, height: 1.45),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '数据库：' + (appDb.dbFilePath ?? '内存库'),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '图片目录：' + appImageDir.path,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
