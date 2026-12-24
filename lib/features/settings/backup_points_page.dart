import '../../platform/material_bridge.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../core/backup.dart';
import '../../core/design_tokens.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';
import 'settings_common.dart';

/// 从备份导入的选择结果：选一份自动备份，或去文件管理器挑其他 zip。
class ImportPick {
  const ImportPick.file() : item = null, pickFile = true;
  const ImportPick.backup(BackupItem this.item) : pickFile = false;

  final BackupItem? item;
  final bool pickFile;
}

/// 备份来源选择页：上面是「选择其他文件」，下面列出 Download 里的自动备份，
/// 点一份交给数据与备份页走原来的覆盖导入流程。
class BackupPointsPage extends StatefulWidget {
  const BackupPointsPage({super.key});

  @override
  State<BackupPointsPage> createState() => _BackupPointsPageState();
}

class _BackupPointsPageState extends State<BackupPointsPage> {
  bool _loading = true;
  List<BackupItem> _files = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final files = await BackupService.list();
    if (!mounted) return;
    setState(() {
      _files = files;
      _loading = false;
    });
  }

  String _title(BackupItem item) {
    final t = BackupService.timeFromName(item.name);
    return t == null ? item.name : fmtTime(t);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: appTopBar(context, title: '从备份导入'),
      body: _loading
          ? const Center(child: AppProgress.circular())
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                8,
                AppSpace.page,
                32,
              ),
              children: [
                AppCard(
                  color: scheme.surfaceContainerLow,
                  child: AppListTile(
                    leading: const Icon(Icons.folder_open_outlined),
                    title: const Text('选择其他文件'),
                    subtitle: const Text('从文件管理器挑一个 zip'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        Navigator.of(context).pop(const ImportPick.file()),
                    semanticLabel: '选择其他文件，从文件管理器挑一个 zip',
                  ),
                ),
                const SizedBox(height: AppSpace.cardGap),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    '自动备份 · Download/recipe_book_backup',
                    style: TextStyle(
                      fontSize: AppType.caption,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (_files.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 28),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.history_toggle_off,
                            size: 28,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.5,
                            ),
                          ),
                          const SizedBox(height: AppSpace.md),
                          Text(
                            '这里还没有自动备份，可用上面的「选择其他文件」',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: AppType.caption,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  AppCard(
                    color: scheme.surfaceContainerLow,
                    child: Column(
                      children: [
                        for (var i = 0; i < _files.length; i++) ...[
                          if (i > 0) const M3EDivider(),
                          AppListTile(
                            leading: const Icon(Icons.restore),
                            title: Text(_title(_files[i])),
                            subtitle: Text(fmtSize(_files[i].size)),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () =>
                                Navigator.of(context)
                                    .pop(ImportPick.backup(_files[i])),
                            semanticLabel:
                                '恢复到 ' +
                                _title(_files[i]) +
                                '，' +
                                fmtSize(_files[i].size),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
