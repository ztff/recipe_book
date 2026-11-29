import '../../platform/material_bridge.dart';

import '../../core/app_settings.dart';
import '../../core/backup.dart';
import '../../core/nav_pages.dart';
import '../../data/db_holder.dart';
import 'about_settings_page.dart';
import 'appearance_settings_page.dart';
import 'cook_settings_page.dart';
import 'data_settings_page.dart';
import 'nav_order_settings_page.dart';
import 'recognition_settings_page.dart';
import 'settings_common.dart';
import '../../widgets/app_surfaces.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import '../../widgets/app_bars.dart';

/// 设置首页：只放统计和分组入口，具体项目各自进二级页。
///
/// 之前把外观、烹饪、识别、备份、关于全堆在一页，手机上要滑好几屏；
/// 现在一页能看到全部入口。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  int _recipeCount = 0;
  int _cookCount = 0;
  int _images = 0;
  DateTime? _lastBackup;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  /// 从二级页返回时刷新统计：那边可能导入了备份、清空了数据。
  void _reload() {
    // 按数据库引用数算，不是目录文件数：备份里只打被引用的，
    // 两个数字要能对得上，不然看到「图片 30」而备份只有 28 会把人搞糊涂。
    // 三次查询放在同一个 try 里：导入时连接会被短暂关掉，这期间一旦重建
    // 页面，没包住的那次查询会直接把 build 抛崩（红屏）。
    var recipes = 0;
    var cooks = 0;
    var images = 0;
    DateTime? last;
    try {
      final rows = appDb.allRecipes();
      recipes = rows.length;
      cooks = rows.fold<int>(0, (s, r) => s + r.cookCount);
      images = appDb.referencedImages().length;
      last = BackupService.lastAt(appDb.getSetting(BackupService.settingKey));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _recipeCount = recipes;
      _cookCount = cooks;
      _images = images;
      _lastBackup = last;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = appSettings.value;
    final themeLabel = switch (s.themeMode) {
      AppThemeMode.system => '跟随系统',
      AppThemeMode.light => '浅色',
      AppThemeMode.dark => '深色',
    };
    final cookTags = <String>[
      if (s.keepAwake) '常亮',
      if (s.timerSound) '响铃',
      if (s.timerVibrate) '震动',
    ];
    return Scaffold(
      appBar: appTopBar(context, title: '设置', back: false),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(child: _stat('菜谱', _recipeCount.toString())),
                  Expanded(child: _stat('图片', _images.toString())),
                  Expanded(child: _stat('做菜记录', _cookCount.toString())),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Column(
              children: [
                AppListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('外观与列表'),
                  subtitle: Text(themeLabel +
                      ' · 字号 ' +
                      (s.textScale * 100).round().toString() +
                      '% · 默认排序 ' +
                      kSortOptions
                          .firstWhere((o) => o.$1 == s.defaultSort,
                              orElse: () => kSortOptions.first)
                          .$2),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(const AppearanceSettingsPage()),
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.soup_kitchen_outlined),
                  title: const Text('烹饪模式'),
                  subtitle: Text(cookTags.isEmpty ? '都没有开' : cookTags.join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(const CookSettingsPage()),
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.tab_outlined),
                  title: const Text('底部导航栏'),
                  subtitle: Text(
                      '顺序：' + [for (final p in s.navOrder) navPageLabel(p)].join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(const NavOrderSettingsPage()),
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.storage_outlined),
                  title: const Text('数据与备份'),
                  subtitle: Text(_lastBackup == null
                      ? '还没备份过 · 导入 / 导出 / 清空'
                      : '上次备份 ' +
                          fmtTime(_lastBackup!) +
                          ' · 导入 / 导出 / 清空'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(const DataSettingsPage()),
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.document_scanner_outlined),
                  title: const Text('识别'),
                  subtitle: const Text('识别规则、重新套用、导出识别记录'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(const RecognitionSettingsPage()),
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('关于'),
                  subtitle: const Text('版本、获取更新、离线说明'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(const AboutSettingsPage()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Column(
      children: [
        Text(value, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 2),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
