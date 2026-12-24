import 'package:material_3_expressive/material_3_expressive.dart';

import '../../platform/material_bridge.dart';

import '../../core/design_tokens.dart';
import '../../core/image_migrate.dart';
import '../../data/db_holder.dart';
import '../../data/image_store.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_surfaces.dart';
import 'settings_common.dart';

/// 图片占用与清理：统计 `images/` 里的文件，并手动清掉没被引用的孤儿图。
///
/// 统计口径与启动清理 [runOrphanCleanup] 一致。清理必须保留那条保护：
/// 引用集为空时只清临时文件，正常图不删——否则读库异常或刚清空数据时，
/// 一次点击就能把留下的照片全抹掉。
class ImageStoragePage extends StatefulWidget {
  const ImageStoragePage({super.key});

  @override
  State<ImageStoragePage> createState() => _ImageStoragePageState();
}

class _ImageStoragePageState extends State<ImageStoragePage> {
  ImageStorageStats? _stats;
  bool _cleaning = false;

  @override
  void initState() {
    super.initState();
    _stats = _readStats();
  }

  ImageStorageStats _readStats() {
    Set<String> refs;
    try {
      refs = appDb.referencedImages();
    } catch (_) {
      // 读不到引用集时按空集处理：保守地只把临时文件算作可清理。
      refs = const {};
    }
    return scanImageStorage(refs);
  }

  Future<void> _clean() async {
    final before = _stats;
    if (before == null || _cleaning || before.reclaimableFiles == 0) return;
    final refsEmpty = before.referencesEmpty;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: Text(refsEmpty ? '清理临时文件？' : '清理孤儿图？'),
        content: Text(
          refsEmpty
              ? '当前没有菜谱引用这些图片，正常图片会保留不删，避免误删。\n\n'
                    '只清理 ' +
                    before.tempFiles.toString() +
                    ' 个临时残留文件（' +
                    fmtSize(before.tempBytes) +
                    '）。'
              : '将删除 ' +
                    before.reclaimableFiles.toString() +
                    ' 个没被菜谱引用的图片文件（' +
                    fmtSize(before.reclaimableBytes) +
                    '），被菜谱引用的图片不受影响。\n\n删除后不可恢复。',
        ),
        actions: [
          AppTextButton(
            muted: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            danger: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _cleaning = true);
    try {
      await runOrphanCleanup(appDb, force: true);
    } catch (_) {}
    final after = _readStats();
    if (!mounted) return;
    setState(() {
      _stats = after;
      _cleaning = false;
    });
    final removed = before.totalFiles - after.totalFiles;
    final freed = before.totalBytes - after.totalBytes;
    showSnack(
      context,
      removed > 0
          ? '已清理 ' + removed.toString() + ' 个文件，释放 ' + fmtSize(freed)
          : '没有可清理的文件',
    );
  }

  String _cleanLabel(ImageStorageStats s) {
    if (_cleaning) return '正在清理…';
    if (s.reclaimableFiles == 0) return '没有可清理的文件';
    final what = s.referencesEmpty ? '临时文件' : '孤儿图';
    return '清理' +
        what +
        '（' +
        s.reclaimableFiles.toString() +
        ' 个 · ' +
        fmtSize(s.reclaimableBytes) +
        '）';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = _stats;
    return Scaffold(
      appBar: appTopBar(context, title: '图片占用与清理'),
      body: s == null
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
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.card),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '图片目录占用',
                          style: TextStyle(
                            fontSize: AppType.caption,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpace.titleGap),
                        Text(
                          fmtSize(s.totalBytes),
                          style: TextStyle(
                            fontSize: AppType.display,
                            fontWeight: AppType.titleWeight,
                            height: 1.2,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: AppSpace.titleGap),
                        Text(
                          s.totalFiles.toString() +
                              ' 个文件 · ' +
                              s.referencedFiles.toString() +
                              ' 张被菜谱引用',
                          style: TextStyle(
                            fontSize: AppType.caption,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.cardGap),
                AppCard(
                  color: scheme.surfaceContainerLow,
                  child: Column(
                    children: [
                      AppListTile(
                        leading: const Icon(Icons.link_outlined),
                        title: const Text('被菜谱引用'),
                        subtitle: Text(
                          s.referencedFiles.toString() +
                              ' 张 · ' +
                              fmtSize(s.referencedBytes),
                        ),
                      ),
                      const M3EDivider(),
                      AppListTile(
                        leading: const Icon(Icons.cleaning_services_outlined),
                        title: const Text('孤儿图（未被引用）'),
                        subtitle: Text(
                          s.orphanFiles.toString() +
                              ' 个 · ' +
                              fmtSize(s.orphanBytes),
                        ),
                      ),
                      const M3EDivider(),
                      AppListTile(
                        leading: const Icon(Icons.hourglass_bottom_outlined),
                        title: const Text('临时残留'),
                        subtitle: Text(
                          s.tempFiles.toString() +
                              ' 个 · ' +
                              fmtSize(s.tempBytes),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.cardGap),
                if (s.protectedFiles > 0) ...[
                  AppCard(
                    color: scheme.surfaceContainerLow,
                    child: AppListTile(
                      leading: const Icon(Icons.shield_outlined),
                      title: Text(
                        '有 ' +
                            s.protectedFiles.toString() +
                            ' 个未引用文件已保护',
                      ),
                      subtitle: const Text(
                        '当前没有任何菜谱引用图片，正常图片暂不清理，避免误删；只清临时残留。',
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.cardGap),
                ],
                SizedBox(
                  width: double.infinity,
                  child: AppFilledButton(
                    key: const ValueKey('clean-orphan-images'),
                    onPressed: _cleaning || s.reclaimableFiles == 0
                        ? null
                        : _clean,
                    child: Text(_cleanLabel(s)),
                  ),
                ),
                const AppNote(
                  '孤儿图是删除菜谱或换封面后留下的文件。清理只动没被引用的图，被菜谱引用的图片不会受影响；引用集为空时只清临时文件。',
                  padding: EdgeInsets.only(left: 4, top: 12),
                ),
              ],
            ),
    );
  }
}