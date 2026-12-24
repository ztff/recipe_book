import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../../platform/material_bridge.dart';

import '../../core/backup.dart';
import '../../core/app_settings.dart';
import '../../core/design_tokens.dart';
import '../../core/lan_share.dart';
import '../../data/backup.dart';
import '../../data/db.dart';
import '../../data/seed.dart';
import '../../data/db_holder.dart';
import '../../data/image_store.dart';
import 'backup_points_page.dart';
import 'cover_check_page.dart';
import 'image_storage_page.dart';
import 'missing_covers_page.dart';
import 'settings_common.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_dialogs.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgets/app_bars.dart';

/// 数据与备份：备份、导出、导入、恢复示例、清空。
class DataSettingsPage extends StatefulWidget {
  const DataSettingsPage({super.key, this.openLanReceive = false});

  /// 从「发给附近设备」的空态跳过来时置 true（1.9.89）。
  ///
  /// 那条空态说明的是"发送方找不到对方"，按钮却落在**本机**的接收开关上——
  /// 这不是同一个方向。所以这里给的是"反过来发"的备用路线：把本机变成
  /// 接收端，让另一台发过来。开关由这次点击直接打开（用户按的就是"去打开接收"），
  /// 面板上的说明和跳过来之后的提示条都写清了这一点。
  final bool openLanReceive;

  @override
  State<DataSettingsPage> createState() => _DataSettingsPageState();
}

class _DataSettingsPageState extends State<DataSettingsPage> {
  bool _busy = false;
  bool _backupBusy = false;
  String? _lastBackup;
  List<BackupItem> _backupFiles = const [];

  /// 「接收附近设备发来的菜谱」那张卡。从空态跳过来时要滚到它，
  /// 不然页面停在这一屏最上面，用户还得自己往下翻一屏。
  final GlobalKey _lanCardKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _refreshBackup();
    _refreshMissingCover();
    _refreshImageStats();
    detectDeviceName().then((n) {
      if (mounted) setState(() => _deviceName = n);
    });
    if (widget.openLanReceive) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealLanReceive());
    }
  }

  /// 打开接收并滚到那张卡（1.9.89）。已经在接收就只滚过去、不重复提示。
  Future<void> _revealLanReceive() async {
    if (!mounted) return;
    final s = appSettings.value;
    final wasOn = s.lanReceive;
    if (!wasOn) updateSettings(s.copyWith(lanReceive: true));
    final ctx = _lanCardKey.currentContext;
    if (ctx != null) {
      await Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        alignment: 0.5,
      );
    }
    if (!mounted) return;
    showSnack(context, wasOn ? '这台已经在接收了' : '已打开接收：让另一台发过来试试');
  }

  String _deviceName = '';

  /// 封面读不出来的菜（1.9.47）：只在名单非空时露一行入口。
  List<RecipeRow> _missingCover = const [];

  /// 图片目录占用（1.9.151）：设置页入口上顺手带一句总大小与可清理数量。
  ImageStorageStats? _imageStats;

  void _refreshImageStats() {
    ImageStorageStats? stats;
    try {
      stats = scanImageStorage(appDb.referencedImages());
    } catch (_) {
      // 导入中途连接关着：先空着，导完会再刷新
      stats = null;
    }
    if (mounted) setState(() => _imageStats = stats);
  }

  String _imageSubtitle() {
    final s = _imageStats;
    if (s == null) return '统计占用、清理未引用的孤儿图';
    if (!s.dirExists || s.totalFiles == 0) return '图片目录暂无文件';
    final base = '共 ' + fmtSize(s.totalBytes);
    if (s.reclaimableFiles > 0) {
      return base +
          ' · 可清理 ' +
          s.reclaimableFiles.toString() +
          ' 个（' +
          fmtSize(s.reclaimableBytes) +
          '）';
    }
    if (s.referencesEmpty && s.orphanFiles > 0) {
      return base + ' · 引用为空，正常图已保护';
    }
    return base + ' · 没有可清理的孤儿图';
  }

  Future<void> _openImageStorage() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ImageStoragePage()));
    _refreshImageStats();
  }

  String _backupSubtitle() {
    if (_backupBusy) return '正在打包…';
    final t = BackupService.lastAt(_lastBackup);
    if (t == null) return '还没备份过';
    // 一行放得下：上次 12-01 18:20 · 每 7 天一次
    return '上次 ' +
        fmtTimeShort(t) +
        ' · 每 ' +
        BackupService.intervalDays.toString() +
        ' 天一次';
  }

  /// 备份文件那句从副标题挪到卡片下面（1.9.74）：这里整幅宽，多长都能换行。
  String _backupNote() {
    if (_backupBusy) return '';
    if (_backupFiles.isEmpty) return 'Download/recipe_book_backup 里暂无文件。';
    final total = _backupFiles.fold<int>(0, (a, b) => a + b.size);
    // 135% 下这行约 21 个汉字宽。1.9.78 把「下载/」改成「Download/」以后，
    // 「…有 1 份，共 8 KB。」正好把「KB。」挤到第二行独占一行。省掉「有 / 共 /
    // 句号」，用「：」「·」隔开，整句落回一行（测在 ui_1978 里守着）。
    return 'Download/recipe_book_backup：' +
        _backupFiles.length.toString() +
        ' 份 · ' +
        fmtSize(total);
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

  /// 重算「封面缺失」名单。导入会换掉整个库和图片目录，必须重算。
  void _refreshMissingCover() {
    List<RecipeRow> rows;
    try {
      rows = appDb.queryMissingCoverRecipes();
    } catch (_) {
      // 导入中途连接是关着的：这一次先不动，导入结束后会再调一次
      return;
    }
    if (mounted) setState(() => _missingCover = rows);
  }

  Future<void> _openMissingCovers() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const MissingCoversPage()));
    _refreshMissingCover();
  }

  /// 封面体检（1.9.54）：进去才扫，回来顺手把缺图名单也刷新一遍
  /// ——体检里换封面会删掉旧文件，理论上不该制造缺图，但别赌。
  Future<void> _openCoverCheck() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const CoverCheckPage()));
    _refreshMissingCover();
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
      showSnack(
        context,
        '已备份到 ' + (r.where ?? '') + '（' + fmtSize(r.bytes) + '）',
      );
    } else {
      showSnack(context, '备份失败：' + (r.error ?? '未知原因'));
    }
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      // 打包 + 读字节 + 清临时文件都在 data 层做完，页面只负责交给系统对话框
      final b = await exportBackupForSave(appDb);
      final uri = await FilePicker.saveFile(
        dialogTitle: '保存备份文件',
        fileName: b.name,
        bytes: b.bytes,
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
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openImport() async {
    final picked = await Navigator.of(context).push<ImportPick>(
      MaterialPageRoute(builder: (_) => const BackupPointsPage()),
    );
    if (picked == null || !mounted) return;
    if (picked.pickFile) {
      await _import();
      return;
    }
    await _restoreBackup(picked.item!);
  }

  Future<void> _import() async {
    final res = await FilePicker.pickFiles(
      dialogTitle: '选择备份文件',
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (res.isEmpty) return;
    final picked = res.first.path;
    if (picked == null || !mounted) return;
    await _runImport(File(picked));
  }

  /// 选一份 Download 里的自动备份恢复（1.9.151）。
  Future<void> _restoreBackup(BackupItem item) async {
    if (!mounted) return;
    final t = BackupService.timeFromName(item.name);
    final label = t == null ? item.name : fmtTime(t);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('从这份备份恢复？'),
        content: Text(
          '会覆盖当前全部菜谱、记录、图片和设置。\n\n' + label + ' · ' + fmtSize(item.size),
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
            child: const Text('恢复'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final file = await BackupService.openForRestore(item.name);
    if (file == null) {
      if (!mounted) return;
      await _refreshBackup();
      if (mounted) showSnack(context, '读取备份失败，可能已被系统删掉');
      return;
    }
    if (!mounted) {
      await discardRestoreCopy(file);
      return;
    }
    await _runImport(file, deleteAfter: true);
  }

  Future<void> _runImport(File file, {bool deleteAfter = false}) async {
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
      final result = await importBackup(file, appDb);
      if (!mounted) return;
      // 库已经重开，设置也换成备份里的那份，页面按新数据重画
      loadSettings();
      await _refreshBackup();
      _refreshMissingCover();
      _refreshImageStats();
      if (!mounted) return;
      setState(() => _busy = false);
      final missing = result.missingImages.length;
      showSnack(
        context,
        missing == 0
            ? '导入完成，已换成备份里的数据'
            : '导入完成，但有 ' + missing.toString() + ' 张配图备份里没带上，这些菜会按「没有封面」显示',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, '导入失败：' + e.toString());
    } finally {
      if (deleteAfter) await discardRestoreCopy(file);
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
          AppTextButton(
            muted: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            danger: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('重置'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    await reseed(appDb);
    await clearAllImages();
    _refreshMissingCover();
    _refreshImageStats();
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
          AppTextButton(
            muted: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            danger: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    appDb.wipeAll();
    await clearAllImages();
    _refreshMissingCover();
    _refreshImageStats();
    if (mounted) showSnack(context, '已清空');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: appTopBar(context, title: '数据与备份'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 32),
        children: [
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Column(
              children: [
                AppListTile(
                  leading: const Icon(Icons.history),
                  title: const Text('备份到 Download'),
                  // 1.9.74：副标题只留"上次什么时候备的"。原来这里还接了一句
                  // 「Download/recipe_book_backup 里暂无文件」，两行塞不下——135%
                  // 下第一行自己就折成两行，第二句被 maxLines:2 整条吃掉，
                  // 屏幕上只剩「上次 …，每 7 天 / 自动一次」。文件数挪到卡片下面。
                  subtitle: Text(_backupSubtitle()),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy || _backupBusy ? null : _backupNow,
                  semanticLabel: '备份到 Download',
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.upload_file_outlined),
                  title: const Text('导出整库备份'),
                  subtitle: const Text('自己选保存位置'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : _export,
                  semanticLabel: '导出整库备份，自己选保存位置',
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('从备份导入'),
                  subtitle: const Text('覆盖当前全部数据'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : _openImport,
                  semanticLabel: '从备份导入，会覆盖当前全部数据',
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.restart_alt),
                  title: const Text('恢复示例菜谱'),
                  subtitle: const Text('清空后重新灌入 8 道示例菜'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : _reseed,
                  semanticLabel: '恢复示例菜谱，会先清空现有菜谱',
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.cardGap),
          // 1.9.111：清空是这一页唯一不可撤销的动作，单独拎出来一张淡红卡。
          // 以前它和上面四行挤在同一张卡里、只把标题字改红——深色主题下
          // error 的 #FFB4AB 和行间的米白在 135% 字号、低亮度里几乎分不出来，
          // 巡检时点「封面体检」手一偏就落在这行上，弹出了删库确认框。
          AppCard(
            color: scheme.error.withValues(alpha: 0.13),
            border: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
            child: AppListTile(
              leading: Icon(Icons.delete_forever_outlined, color: scheme.error),
              title: Text(
                '清空全部数据',
                style: TextStyle(
                  color: scheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '不可撤销，图片文件一起删',
                style: TextStyle(color: scheme.error),
              ),
              onTap: _busy ? null : _wipe,
              semanticLabel: '清空全部数据，不可撤销，图片文件一起删',
            ),
          ),
          // 批一 U10：AppNote 默认 top 8、下面跟 SizedBox 12——135% 下这行浅灰
          // 说明离上面那张红卡只有 8dp、离下面那张卡 12dp，读起来像"粘"在
          // 红卡上。上下改成 16 / 12，两头都拉开一点。
          if (_backupNote().isNotEmpty)
            AppNote(
              _backupNote(),
              padding: const EdgeInsets.only(left: 4, top: 16),
            ),
          const SizedBox(height: AppSpace.cardGap),
          if (_missingCover.isNotEmpty)
            AppCard(
              color: scheme.surfaceContainerLow,
              child: AppListTile(
                leading: const Icon(Icons.broken_image_outlined),
                title: Text(
                  '有 ' + _missingCover.length.toString() + ' 道菜的封面图找不到了',
                ),
                subtitle: const Text('记录都在，只是图读不出来；点开重新配封面'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _busy ? null : _openMissingCovers,
              ),
            ),
          if (_missingCover.isNotEmpty)
            const SizedBox(height: AppSpace.cardGap),
          AppCard(
            color: scheme.surfaceContainerLow,
            child: AppListTile(
              leading: const Icon(Icons.screenshot_monitor_outlined),
              title: const Text('封面体检'),
              subtitle: const Text(kCoverCheckSubtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: _busy ? null : _openCoverCheck,
              semanticLabel: '封面体检',
            ),
          ),
          const SizedBox(height: AppSpace.cardGap),
          AppCard(
            key: _lanCardKey,
            color: scheme.surfaceContainerLow,
            child: ValueListenableBuilder<AppSettings>(
              valueListenable: appSettings,
              builder: (context, s, _) => AppSwitchTile(
                leading: const Icon(Icons.wifi_tethering),
                title: const Text('接收附近设备发来的菜谱'),
                // 1.9.65：副标题只留"开/关"这一句。M3E 的 supportingText 写死
                // 两行，135% 字号下 30 多个字必然被省略号吃掉半句——注释挪到
                // 卡片下面的脚注里，那里是整幅宽、能换行。
                subtitle: Text(
                  s.lanReceive ? '开着：同一 Wi-Fi 下能接收' : '关着：收不到别人发来的菜谱',
                ),
                value: s.lanReceive,
                onChanged: (v) {
                  updateSettings(s.copyWith(lanReceive: v));
                  showSnack(context, v ? '已开启接收' : '已停止接收');
                },
              ),
            ),
          ),
          ValueListenableBuilder<AppSettings>(
            valueListenable: appSettings,
            builder: (context, s, _) => AppNote(
              s.lanReceive
                  ? (_deviceName.isEmpty
                        ? '对方会按设备名在列表里找这台'
                        : '本机名：' + _deviceName + '，对方按这个名字找这台')
                  : '打开后才占端口，系统也只在那一刻问防火墙。',
            ),
          ),
          const SizedBox(height: AppSpace.cardGap),
          AppCard(
            color: scheme.surfaceContainerLow,
            child: AppListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('图片占用与清理'),
              subtitle: Text(_imageSubtitle()),
              trailing: const Icon(Icons.chevron_right),
              onTap: _busy ? null : _openImageStorage,
              semanticLabel: '图片占用与清理，' + _imageSubtitle(),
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
