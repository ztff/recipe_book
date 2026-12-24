import '../../platform/material_bridge.dart';

import 'package:package_info_plus/package_info_plus.dart';

import '../../core/design_tokens.dart';
import '../../core/paths.dart';
import '../../core/update_checker.dart';
import '../../data/db_holder.dart';
import 'settings_common.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_bars.dart';

/// 关于：版本、获取更新、本地数据与联网说明、数据路径。
class AboutSettingsPage extends StatefulWidget {
  const AboutSettingsPage({super.key});

  @override
  State<AboutSettingsPage> createState() => _AboutSettingsPageState();
}

class _AboutSettingsPageState extends State<AboutSettingsPage> {
  String _version = '';
  int _recipes = 0;
  int _images = 0;
  int _cooks = 0;

  @override
  void initState() {
    super.initState();
    _loadVersion();
    _loadCounts();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = info.version);
    } catch (_) {
      // 读不到版本号不影响其他功能
    }
  }

  /// 「这台设备」那行的数（1.9.126 · U20r）。
  ///
  /// 口径和设置主页三格一致：菜谱 = 库里的行数、图片 = 被引用的张数、
  /// 记录 = cookCount 之和。**不是**目录里的文件数——备份只打包被引用的，
  /// 两个数字对不上比不显示更糟（设置页 1.8.x 踩过）。
  void _loadCounts() {
    var recipes = 0;
    var images = 0;
    var cooks = 0;
    try {
      final rows = appDb.allRecipes();
      recipes = rows.length;
      cooks = rows.fold<int>(0, (s, r) => s + r.cookCount);
      images = appDb.referencedImages().length;
    } catch (_) {
      // 导入备份会短暂关连接，拿不到就当 0，不在这里报错
    }
    if (!mounted) return;
    setState(() {
      _recipes = recipes;
      _images = images;
      _cooks = cooks;
    });
  }

  /// 获取更新只把发布页交给系统浏览器；应用自身不发起更新请求。
  Future<void> _openRelease() async {
    final ok = await openReleasePage();
    if (!mounted) return;
    if (ok) {
      showSnack(context, '已打开更新页面，看看有没有新版本');
    } else {
      showSnack(context, '打不开浏览器，手动访问 ' + kReleasePage);
    }
  }

  /// 第三方包的开源许可。
  ///
  /// `LicenseRegistry` 的内容由 pub 在构建时注入（每个依赖的 LICENSE 文件），
  /// 所以这一页里列的是真实的包名与条款，不是我们手抄的一份清单。
  void _openLicenses() {
    showLicensePage(
      context: context,
      applicationName: '我的食谱',
      applicationVersion: _version.isEmpty ? null : 'v' + _version,
      applicationLegalese: 'MIT License',
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sub = TextStyle(color: scheme.onSurfaceVariant, height: 1.45);
    return Scaffold(
      appBar: appTopBar(context, title: '关于'),
      // 1.9.126（U20r）：原来一整张卡到 1/3 处就结束，下面 1400px 全是纸。
      // 长内容不是硬凑出来的——拆成两张（版本 / 数据位置），每张只讲一件事，
      // 顺带把"这台设备现在有多少东西"和"开源许可在哪看"补上。
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.page,
          AppSpace.sm,
          AppSpace.page,
          AppSpace.xxl,
        ),
        children: [
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.card,
                16,
                AppSpace.card,
                12,
              ),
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
                        height: 36,
                        child: const Text('获取更新'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '本地优先：所有菜谱、照片与记录默认只保存在这台设备上，无账号、无云同步、无后台上传。'
                    '只有你主动使用链接导入时，应用才会访问对应菜谱站点和图片 CDN；'
                    '「获取更新」只是交给系统浏览器打开发布页，应用自身不发起更新请求。',
                    style: sub,
                  ),
                  const SizedBox(height: AppSpace.pair),
                  Text('本项目代码由 AI 辅助编写，以 MIT 协议开源。', style: sub),
                  const SizedBox(height: AppSpace.pair),
                  Align(
                    alignment: Alignment.centerLeft,
                    // 不用 AppTextButton：M3E 按钮自带十几 dp 的行内左内距，
                    // 摆在这一列正文下面会整体右移，左边界和上面两段字对不上
                    // （实测差 42px）。这一行只是"再往里看一层"的入口，
                    // 一个可点的文字 + 墨色就够，也不必占强调色配额。
                    child: AppTappable(
                      onTap: _openLicenses,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      semanticLabel: '查看开源许可',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          '查看开源许可',
                          style: TextStyle(
                            fontSize: AppType.caption,
                            height: 1.4,
                            color: scheme.onSurface,
                            decoration: TextDecoration.underline,
                            decorationColor: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.cardGap),
          AppCard(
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
                    '数据位置',
                    style: TextStyle(
                      fontSize: AppType.label,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _PathBlock(
                    label: '数据库',
                    path: appDb.dbFilePath ?? '内存库',
                    scheme: scheme,
                  ),
                  const SizedBox(height: AppSpace.md),
                  _PathBlock(
                    label: '图片目录',
                    path: appImageDir.path,
                    scheme: scheme,
                  ),
                  const SizedBox(height: AppSpace.md),
                  // 一条发丝线把"文件在哪"和"里面有多少"分开：两件事阅读时
                  // 不需要来回比，但放在同一张卡里能省一次上下滚动。
                  Container(height: 1, color: scheme.outlineVariant),
                  const SizedBox(height: AppSpace.md),
                  Text(
                    '这台设备：' +
                        _recipes.toString() +
                        ' 道菜 · ' +
                        _images.toString() +
                        ' 张图 · ' +
                        _cooks.toString() +
                        ' 次做菜记录',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      height: 1.45,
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
    final style = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: scheme.onSurfaceVariant, height: 1.45);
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
