import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/backup.dart';
import '../../core/app_settings.dart';
import '../../core/lan_share.dart';
import '../../core/paths.dart';
import '../../data/backup.dart';
import '../../data/seed.dart';
import '../../main.dart';
import 'settings_common.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_dialogs.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import '../../widgets/app_bars.dart';

/// 数据与备份：备份、导出、导入、恢复示例、清空。
class DataSettingsPage extends StatefulWidget {
  const DataSettingsPage({super.key});

  @override
  State<DataSettingsPage> createState() => _DataSettingsPageState();
}

class _DataSettingsPageState extends State<DataSettingsPage> {
  bool _busy = false;
  bool _backupBusy = false;
  String? _lastBackup;
  List<BackupItem> _backupFiles = const [];

  @override
  void initState() {
    super.initState();
    _refreshBackup();
    detectDeviceName().then((n) {
      if (mounted) setState(() => _deviceName = n);
    });
  }

  String _deviceName = '';

  String _backupSubtitle() {
    if (_backupBusy) return '正在打包…';
    final t = BackupService.lastAt(_lastBackup);
    final when = t == null
        ? '还没备份过'
        : '上次 ' + fmtTime(t) + '，每 ' + BackupService.intervalDays.toString() + ' 天自动一次';
    if (_backupFiles.isEmpty) {
      return when + '\n下载/recipe_book_backup 里暂无文件';
    }
    final total = _backupFiles.fold<int>(0, (a, b) => a + b.size);
    final keep = '下载/recipe_book_backup 有 ' +
        _backupFiles.length.toString() +
        ' 份，共 ' +
        fmtSize(total) +
        '（不限份数）';
    return when + '\n' + keep;
  }

  Future<void> _refreshBackup() async {
    final last = appDb.getSetting(BackupService.settingKey);
    final files = await BackupService.list();
    if (!mounted) return;
    setState(() {
      _lastBackup = last;
      _backupFiles = files;
    });
  }

  Future<void> _backupNow() async {
    setState(() => _backupBusy = true);
    // 引用的图片名在进 BackupService 之前就要算好，这中间也可能撞上导入
    // 关连接的瞬间；查不到就按「不带图」备份，别让整个动作抛出去。
    Set<String> images = const {};
    try {
      images = appDb.referencedImages();
    } catch (_) {}
    final r = await BackupService.run(
      snapshot: (path) => appDb.snapshotTo(path),
      onlyImages: images,
    );
    if (!mounted) return;
    setState(() => _backupBusy = false);
    if (r.ok) {
      appDb.setSetting(
        BackupService.settingKey,
        DateTime.now().toIso8601String(),
      );
      await _refreshBackup();
      if (!mounted) return;
      showSnack(context, '已备份到 ' + (r.where ?? '') + '（' + fmtSize(r.bytes) + '）');
    } else {
      showSnack(context, '备份失败：' + (r.error ?? '未知原因'));
    }
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    File? tmp;
    try {
      final stamp = DateTime.now().toIso8601String().substring(0, 10);
      final name = 'recipe_book_' + stamp + '.zip';
      // 先打包到临时目录，再交给系统「保存到文件」对话框，由用户决定落在哪
      final tmpDir = await getTemporaryDirectory();
      tmp = File(p.join(tmpDir.path, name));
      await exportBackup(appDb, tmp.path);
      final bytes = await tmp.readAsBytes();
      final uri = await FilePicker.saveFile(
        dialogTitle: '保存备份文件',
        fileName: name,
        bytes: bytes,
        mimeType: 'application/zip',
      );
      if (!mounted) return;
      if (uri == null) {
        showSnack(context, '已取消保存');
      } else {
        showSnack(context, '备份已保存，请自行放到网盘或另一台设备上');
      }
    } catch (e) {
      if (mounted) showSnack(context, '导出失败：' + e.toString());
    } finally {
      try {
        if (tmp != null && await tmp.exists()) await tmp.delete();
      } catch (_) {}
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final res = await FilePicker.pickFiles(
      dialogTitle: '选择备份文件',
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (res.isEmpty) return;
    final picked = res.first.path;
    if (picked == null) return;
    setState(() => _busy = true);
    // 导入过程中连接会短暂关闭再重开，这期间任何一次 rebuild 都可能读到
    // 「Database has been closed」。用一层不可关闭的遮罩把这几百毫秒挡在
    // UI 之外，别让用户在这个空窗里点出别的页面。
    final nav = Navigator.of(context, rootNavigator: true);
    showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AppAlertDialog(
          title: Text('正在导入备份'),
          content: Row(
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: AppProgress.circular(size: 22, strokeWidth: 2),
              ),
              SizedBox(width: 16),
              Expanded(child: Text('请不要离开…')),
            ],
          ),
        ),
      ),
    ).ignore();
    try {
      final result = await importBackup(File(picked), appDb);
      if (!mounted) return;
      // 库已经重开，设置也换成备份里的那份，页面按新数据重画
      loadSettings();
      await _refreshBackup();
      if (!mounted) return;
      setState(() => _busy = false);
      final missing = result.missingImages.length;
      showSnack(
          context,
          missing == 0
              ? '导入完成，已换成备份里的数据'
              : '导入完成，但有 ' + missing.toString() + ' 张配图在备份里缺失，对应封面会是空白');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, '导入失败：' + e.toString());
    } finally {
      if (mounted) nav.pop();
    }
  }

  Future<void> _reseed() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('重置为示例菜谱？'),
        content: const Text('会删掉现有全部菜谱、记录、采购清单和图片文件。'),
        actions: [
          AppTextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          AppFilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('重置')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    await reseed(appDb);
    if (await appImageDir.exists()) {
      for (final f in appImageDir.listSync().whereType<File>()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    if (mounted) {
      setState(() => _busy = false);
      showSnack(context, '已恢复示例数据');
    }
  }

  Future<void> _wipe() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('清空全部数据？'),
        content: const Text('菜谱、做菜记录、采购清单都会被删除，图片文件也会清掉。'),
        actions: [
          AppTextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          AppFilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('清空')),
        ],
      ),
    );
    if (ok != true) return;
    appDb.wipeAll();
    if (await appImageDir.exists()) {
      for (final f in appImageDir.listSync().whereType<File>()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    if (mounted) showSnack(context, '已清空');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: appTopBar(context, title: '数据与备份'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Column(
              children: [
                AppListTile(
                  leading: const Icon(Icons.history),
                  title: const Text('备份到 Download'),
                  subtitle: Text(_backupSubtitle()),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy || _backupBusy ? null : _backupNow,
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.upload_file_outlined),
                  title: const Text('导出整库备份'),
                  subtitle: const Text('自己选保存位置'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : _export,
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('从备份导入'),
                  subtitle: const Text('覆盖当前全部数据'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : _import,
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.restart_alt),
                  title: const Text('恢复示例菜谱'),
                  subtitle: const Text('清空后重新灌入 8 道示例菜'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : _reseed,
                ),
                const M3EDivider(),
                AppListTile(
                  leading: Icon(Icons.delete_forever_outlined, color: scheme.error),
                  title: Text('清空全部数据', style: TextStyle(color: scheme.error)),
                  onTap: _busy ? null : _wipe,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            color: scheme.surfaceContainerLow,
            child: ValueListenableBuilder<AppSettings>(
              valueListenable: appSettings,
              builder: (context, s, _) => AppSwitchTile(
                leading: const Icon(Icons.wifi_tethering),
                title: const Text('接收附近设备发来的菜谱'),
                subtitle: Text(
                  s.lanReceive
                      ? '开着：同一 Wi-Fi 下别的设备能把菜谱发到这台'
                          + (_deviceName.isEmpty ? '' : '（本机名：' + _deviceName + '）')
                      : '关着：搜不到这台设备，也收不到别人发来的菜谱',
                ),
                value: s.lanReceive,
                onChanged: (v) {
                  updateSettings(s.copyWith(lanReceive: v));
                  showSnack(context, v ? '已开启接收' : '已停止接收');
                },
              ),
            ),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: 20),
              child: Center(child: AppProgress.circular()),
            ),
        ],
      ),
    );
  }
}
