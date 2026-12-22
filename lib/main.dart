import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'platform/material_bridge.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/app_settings.dart';
import 'core/backup.dart';
import 'core/design_tokens.dart';
import 'core/diag.dart';
import 'core/image_migrate.dart';
import 'core/lan_share.dart';
import 'core/ocr_bench.dart';
import 'core/paths.dart';
import 'core/share_intake.dart';
import 'core/theme.dart';
import 'data/backup.dart';
import 'data/cover_kind_sweep.dart';
import 'data/db.dart';
import 'data/db_holder.dart';
import 'data/lan_payload.dart';
import 'data/seed.dart';
import 'widgets/app_buttons.dart';
import 'widgets/app_dialogs.dart';
import 'widgets/app_feedback.dart';

/// `appDb` 已搬到 `data/db_holder.dart`；这里只做转发，
/// 老代码（含测试里的 `app.appDb = db`）继续可用，但 `lib` 内部不再需要
/// 为了拿数据库去 import 入口文件。
export 'data/db_holder.dart' show appDb, hasAppDb;

/// 启动期日志：写到可执行文件旁边，便于排查"窗口一闪就没"的问题。
void _log(String msg) {
  try {
    final dir = File(Platform.resolvedExecutable).parent.path;
    final f = File(p.join(dir, 'startup.log'));
    f.writeAsStringSync(
      DateTime.now().toIso8601String() + '  ' + msg + '\n',
      mode: FileMode.append,
      flush: true,
    );
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _log('main start');
  await diagInit();
  diag('main.start');
  try {
    final dataDir = await resolveDataDir();
    _log('dataDir=' + dataDir.path);
    appImageDir = Directory(p.join(dataDir.path, 'images'));
    await appImageDir.create(recursive: true);
    _log('imageDir ready');
    appDb = await AppDb.open(dataDir: dataDir);
    _log('db opened at ' + (appDb.dbFilePath ?? '?'));
    final seeded = await ensureSeed(appDb);
    _log('seed=' + seeded.toString());
    // 1.9.127 A8（甲）：清掉 OCR 导入留下的「没有名字」的用料行。
    // 幂等，正常库一次查 0 行；有就顺手把菜名记进 backup.log，
    // 免得用户只看到「食材 0 种」却不知道是哪道菜。
    final nameless = appDb.purgeNamelessIngredients();
    if (nameless.rows > 0) {
      await _blog(
        'nameless ingredients removed=' +
            nameless.rows.toString() +
            ' in ' +
            nameless.recipes.join('、'),
      );
    }
    loadSettings();
    _log('settings loaded');
    // 压测批量入口：只在测试包里、且设备上有队列文件时才接管，
    // 跑完自己 exit。正式包在第一步判断包名时就返回 false。
    if (await maybeRunOcrBench()) return;
    _setupLanShare();
    runApp(const RecipeApp());
    _log('runApp called');
    diag('main.runApp');
    // 1.9.129：系统「分享」进来的链接入口（Android）。不占启动时间，失败静默。
    if (Platform.isAndroid) initShareIntake();
    // 都不挡启动：等第一帧画完再在后台跑
    _backgroundJobs();
  } catch (e, st) {
    _log('STARTUP_ERROR: ' + e.toString() + '\n' + st.toString());
    runApp(BootErrorApp(message: e.toString()));
  }
}

/// 局域网分享的接收端：跟着设置开关启停，收到先问「收不收」，收下才落库。
/// 收菜谱不走任何服务器，只是同一 Wi-Fi 下两台设备直连。
void _setupLanShare() {
  final rx = LanReceiver.instance;
  rx.save = (json) async => saveIncomingRecipe(appDb, json);
  // 1.7.48：落库之前必须过用户这一关。同一 Wi-Fi 下的任何设备都能往这里发，
  // 以前是「收到就存」，等于把写库权限开放给整个网段。
  rx.askAccept = (req) async {
    final ctx = rootNavigatorKey.currentContext;
    // 界面还没起来（或已经销毁）：不收。宁可丢一条，也不能绕过用户改数据。
    if (ctx == null || !ctx.mounted) return false;
    final detail = StringBuffer();
    if (req.ingredientCount > 0) {
      detail.write(req.ingredientCount.toString() + ' 样料');
    }
    if (req.stepCount > 0) {
      if (detail.isNotEmpty) detail.write(' · ');
      detail.write(req.stepCount.toString() + ' 步');
    }
    if (req.imageCount > 0) {
      if (detail.isNotEmpty) detail.write(' · ');
      detail.write(req.imageCount.toString() + ' 张图');
    }
    final ok = await showAppDialog<bool>(
      context: ctx,
      barrierDismissible: false,
      builder: (_) => AppAlertDialog(
        title: const Text('收到一道菜谱'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('来自「' + req.label + '」'),
            const SizedBox(height: AppSpace.pair),
            Text(req.name.isEmpty ? '（没有名字）' : req.name),
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(detail.toString()),
            ],
          ],
        ),
        actions: [
          AppTextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('不接收'),
          ),
          AppFilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('收下'),
          ),
        ],
      ),
    );
    return ok == true;
  };
  rx.onArrived = (name, req) {
    appSnack('收到「' + req.label + '」发来的「' + name + '」');
  };
  rx.sync(appSettings.value.lanReceive);
}

/// 距上次备份超过 [BackupService.intervalDays] 天就悄悄备一份。
///
/// 失败不打扰用户：备份是保险，不是主流程；设置页里能看到上次备份时间和
/// 手动触发，真出问题时再管。
/// 启动后的后台杂活：先整理存量图片（腾空间），再按需备份。
///
/// 只在「当前没在导入备份」时动手：导入会把连接关掉几百毫秒，
/// 这时候跑迁移/备份只会撞上已关闭的连接。
Future<void> _backgroundJobs() async {
  if (importingBackup) return;
  try {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (importingBackup) return;
    diag('bg.migrate begin');
    final n = await runImageMigration(appDb);
    diag('bg.migrate done n=' + n.toString());
    await _blog('migrate converted=' + n.toString());
    if (importingBackup) return;
    // 1.9.126：把"这张封面是不是截图裁的"判一遍存进库（`recipes.cover_kind`）。
    // 放在图片迁移之后：老方块封面得先转成 16:9，判的才是最终那张图。
    // 判据要解缩略图，几百道菜一次跑不完，只跑一批，剩下的下次启动接着来。
    diag('bg.coverSweep begin');
    final kinds = await sweepCoverKinds(appDb);
    diag('bg.coverSweep done kinds=' + kinds.toString());
    await _blog('cover kinds=' + kinds.toString());
    if (importingBackup) return;
    diag('bg.orphan begin');
    final gone = await runOrphanCleanup(appDb);
    diag('bg.orphan done gone=' + gone.toString());
    await _blog('orphans removed=' + gone.toString());
  } catch (e) {
    diag('bg.error ' + e.toString());
    await _blog('migrate error ' + e.toString());
  }
  await _autoBackup();
}

Future<void> _autoBackup() async {
  try {
    await Future<void>.delayed(const Duration(seconds: 3));
    await _blog('tick');
    if (importingBackup) return;
    final due = await BackupService.shouldRun(
      appDb.getSetting(BackupService.settingKey),
    );
    await _blog('due=' + due.toString());
    if (!due) return;
    diag('bg.backup begin');
    final r = await BackupService.run(
      snapshot: (path) => appDb.snapshotTo(path),
      onlyImages: appDb.referencedImages(),
    );
    diag(
      'bg.backup done ok=' +
          r.ok.toString() +
          ' bytes=' +
          r.bytes.toString() +
          ' err=' +
          (r.error ?? '-'),
    );
    await _blog('ok=' + r.ok.toString() + ' where=' + (r.where ?? '-') + ' bytes=' + r.bytes.toString() + ' err=' + (r.error ?? '-'));
    if (r.ok) {
      appDb.setSetting(
        BackupService.settingKey,
        DateTime.now().toIso8601String(),
      );
      _log('backup ok -> ' + (r.where ?? ''));
    } else {
      _log('backup failed: ' + (r.error ?? '?'));
    }
  } catch (e, st) {
    await _blog('error ' + e.toString() + ' | ' + st.toString().split('\n').take(3).join(' / '));
  }
}

/// 备份流程的日志。release 包里看不到控制台，写到外部目录的 backup.log，
/// 这样出问题时 adb 能直接拉走。
Future<void> _blog(String msg) async {
  diag('blog ' + msg);
  final line = DateTime.now().toIso8601String() + '  ' + msg + '\n';
  for (final dir in await _logDirs()) {
    try {
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final f = File(p.join(dir.path, 'backup.log'));
      // 只在排查问题时有用，别让它无限长
      if (f.existsSync() && f.lengthSync() > 64 * 1024) {
        f.writeAsStringSync('', flush: true);
      }
      f.writeAsStringSync(line, mode: FileMode.append, flush: true);
      return;
    } catch (_) {}
  }
}

Future<List<Directory>> _logDirs() async {
  final out = <Directory>[];
  try {
    final d = await getExternalStorageDirectory();
    if (d != null) out.add(d);
  } catch (_) {}
  out.add(appImageDir.parent);
  return out;
}

class BootErrorApp extends StatelessWidget {
  const BootErrorApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    // 1.9.99：以前这里是 `buildTheme(Brightness.light)` 写死的——启动就在
    // 深色模式下的用户，唯一能看到的一屏错误页是刺眼的亮白。这里没有
    // WidgetsApp 可问，直接读平台的亮度。
    final brightness = PlatformDispatcher.instance.platformBrightness;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(brightness),
      // 包一层 Builder：下面那句 `Theme.of(context)` 读的是 MaterialApp **之上**
      // 的 context，拿不到这里传的 theme（一直拿的是默认主题）。错误页本来就
      // 该用哪套色就用哪套，顺手摆正。
      home: Builder(
        builder: (context) => Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: AppSpace.xxl),
                  const Icon(Icons.error_outline, size: 40),
                  const SizedBox(height: 12),
                  Text(
                    '启动失败',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  // 1.9.99：启动异常的 message 里通常是一整段堆栈，几十行。
                  // 以前 Column 里直接塞 SelectableText，既没 Expanded 也没滚动，
                  // 长文案必溢出成黄黑条纹——偏偏"最需要看错误信息"的那一屏
                  // 恰好什么都看不清。这里给一个可滚动的弹性区。
                  Expanded(
                    child: SingleChildScrollView(
                      child: SelectableText(message),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('详细堆栈已写入程序目录下的 startup.log'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
