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
                  _PathBlock(
                    label: '数据库',
                    path: appDb.dbFilePath ?? '内存库',
                    scheme: scheme,
                  ),
                  const SizedBox(height: 10),
                  _PathBlock(
                    label: '图片目录',
                    path: appImageDir.path,
                    scheme: scheme,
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

/// U+2060 零宽 word joiner：跟着前一个字符走，不允许在它和下一个字符之间断行。
const String _wordJoiner = '\u2060';

/// 路径里每个 `/` 后面塞一个 word joiner。
///
/// 135% 字号下「数据库：/data/user/0/…」会在 `/` 后面折行，行尾悬着一撇
/// 像路径被截断了（1.9.92）。绑住以后段内不再断。
String noBreakPath(String path) => path.replaceAll('/', '/$_wordJoiner');

/// 按 `/` 切段，斜杠留在段尾。
///
/// 只插 word joiner 还不够：整条路径仍然是一个"没有空格的超长词"，引擎
/// 会在任意字符间硬切（`ima` / `ges` 那种）。切成段交给 [Wrap]，换行点就
/// 只会落在斜杠后面，读起来像一条路径而不是几截碎片。
List<String> pathSegments(String path) {
  final out = <String>[];
  var start = 0;
  for (var i = 0; i < path.length; i++) {
    if (path[i] == '/') {
      out.add(path.substring(start, i + 1));
      start = i + 1;
    }
  }
  if (start < path.length) out.add(path.substring(start));
  return out.isEmpty ? <String>[path] : out;
}

/// 标签一行、路径一行（按斜杠分段换行）。
///
/// 挤成「标签：路径」一行时，标签先吃掉十几字符的宽度，长路径更早折行；
/// 分开以后路径从行首开始。
class _PathBlock extends StatelessWidget {
  const _PathBlock({
    required this.label,
    required this.path,
    required this.scheme,
  });

  final String label;
  final String path;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          height: 1.45,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: style),
        const SizedBox(height: 1),
        Wrap(
          spacing: 0,
          runSpacing: 0,
          children: [
            for (final seg in pathSegments(path))
              Text(noBreakPath(seg), style: style),
          ],
        ),
      ],
    );
  }
}
