import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../core/paths.dart';
import 'db.dart';

/// 打包数据库 + 图片成一个 zip，返回目标路径。
///
/// 只打数据库里真正引用到的图片，和自动备份保持一致；目录里删菜谱留下的
/// 孤儿文件不再混进去。
///
/// 库文件走 [AppDb.snapshotTo]（VACUUM INTO）而不是直接拷活动库：
/// 裸拷在 WAL 或并发写入时可能拿到半截事务，打出来的包自己都打不开。
/// 导出好的备份包：只带名字和字节，页面不再碰临时文件。
class TempBackup {
  const TempBackup({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// 打包到临时目录再读成字节，读完就把临时文件删掉。
/// 给「保存到文件」对话框用：UI 只需要名字 + 字节。
Future<TempBackup> exportBackupForSave(AppDb db) async {
  final stamp = DateTime.now().toIso8601String().substring(0, 10);
  final name = 'recipe_book_' + stamp + '.zip';
  final tmpDir = await getTemporaryDirectory();
  final tmp = File(p.join(tmpDir.path, name));
  try {
    await exportBackup(db, tmp.path);
    final bytes = await tmp.readAsBytes();
    return TempBackup(name: name, bytes: bytes);
  } finally {
    try {
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
  }
}

/// 手动导出和自动备份必须是同一套口径，否则「手动备份能用、自动备份坏」
/// 这种问题排查起来最费劲。
Future<String> exportBackup(AppDb db, String destPath) async {
  final encoder = ZipFileEncoder();
  encoder.create(destPath);
  final snapshot = File(_snapshotPath(destPath));
  try {
    db.snapshotTo(snapshot.path);
    if (await snapshot.exists()) {
      await encoder.addFile(snapshot, 'recipe_book.sqlite');
    }
    final used = db.referencedImages();
    if (await appImageDir.exists()) {
      for (final f in appImageDir.listSync().whereType<File>()) {
        final base = p.basename(f.path);
        if (!used.contains(base)) continue;
        await encoder.addFile(f, 'images/' + base);
      }
    }
  } finally {
    try {
      if (await snapshot.exists()) await snapshot.delete();
    } catch (_) {}
  }
  await encoder.close();
  return destPath;
}

/// 快照临时文件放在目标包旁边，避免跨盘/跨文件系统时 VACUUM INTO 写不进去。
String _snapshotPath(String destPath) => destPath + '.snapshot.sqlite';

/// 导入结果：主要是「有多少张配图在备份里找不到」。
///
/// 图缺了不影响导入（菜谱文字才是主体），但必须让用户知道，
/// 否则封面一片空白会以为是应用坏了。
class ImportResult {
  const ImportResult({this.missingImages = const []});
  final List<String> missingImages;
}

/// 正在导入备份。导入过程中连接会被关掉几百毫秒，启动期的后台杂活
/// （图片迁移、孤儿清理、自动备份）要避开这段，否则会撞上已关闭的连接。
/// 只是尽力而为的开关：撞上了也各有 try/catch 兜底，不会崩。
bool importingBackup = false;

/// 解包覆盖本地库。导入完连接会自己重开，页面不用重启就能看到新数据。
///
/// 顺序是：先把备份里的库落到同目录临时文件并试打开 → 换图片 → 关连接、
/// 换库文件、重开。前面任何一步失败，旧库都还是完整的。
///
/// 返回 [ImportResult]，其中 `missingImages` 是「库里引用了、但包和本地都
/// 找不到」的图片名。导入本身不因此失败（数据比图重要），由界面提示用户。
Future<ImportResult> importBackup(File zipFile, AppDb db) async {
  importingBackup = true;
  final tmp = await Directory.systemTemp.createTemp('rb_backup');
  try {
    // 1.7.49：先看包本身多大，再限制解出来的总量。
    // 以前只解不设限，一个几 MB 的压缩炸弹能把系统临时目录写满。
    final zipBytes = await zipFile.length();
    if (zipBytes > 256 * 1024 * 1024) {
      throw Exception(
        '备份包太大（' + (zipBytes ~/ (1024 * 1024)).toString() + 'MB），不像一份菜谱备份',
      );
    }
    await extractFileToDisk(
      zipFile.path,
      tmp.path,
      maxSize: 512 * 1024 * 1024,
    );
    final incoming = File(p.join(tmp.path, 'recipe_book.sqlite'));
    if (!await incoming.exists()) {
      throw Exception('备份包里没有 recipe_book.sqlite');
    }
    final dbPath = db.dbFilePath;
    if (dbPath == null) {
      throw Exception('数据库路径未知，无法导入');
    }

    // 先落临时文件：复制中途出错也不会碰到正在用的库
    final staging = File('$dbPath.importing');
    await incoming.copy(staging.path);

    // 换个连接试开一下，确认这是能用的菜谱库。坏包要在这里就拦住，
    // 不能等到覆盖完才发现打不开。顺手把库引用的图片名记下来，
    // 后面用来判断备份里是不是缺图。
    final referenced = <String>{};
    final probe = sqlite3.open(staging.path);
    try {
      probe.select('SELECT COUNT(*) FROM recipes');
      void collect(String sql) {
        for (final row in probe.select(sql)) {
          final n = row['image_path'] as String?;
          if (n != null && n.isNotEmpty) referenced.add(n);
        }
      }

      collect('SELECT image_path FROM recipes WHERE image_path IS NOT NULL');
      try {
        // 很老的备份没有 steps.image_path 这一列
        collect('SELECT image_path FROM steps WHERE image_path IS NOT NULL');
      } catch (_) {}
    } catch (e) {
      throw Exception('备份里的数据库打不开：' + e.toString());
    } finally {
      probe.close();
    }

    // 换图片：先整目录拷到同级临时目录，全部成功后再一次性换上去。
    // 中途失败（空间不足、权限、包内坏图）只丢临时目录，旧图一张不动；
    // 不能像以前那样先清空旧目录再拷，那样一失败用户的封面就全没了。
    final imgSrc = Directory(p.join(tmp.path, 'images'));
    if (await imgSrc.exists()) {
      final incomingImages = imgSrc.listSync().whereType<File>().toList();
      // 备份里没有图就别动本地图片：换了也只会留下空目录 + 一堆孤儿文件。
      if (incomingImages.isNotEmpty) {
        await appImageDir.create(recursive: true);
        final stagingImg = Directory(appImageDir.path + '.importing');
        try {
          if (await stagingImg.exists()) {
            await stagingImg.delete(recursive: true);
          }
          await stagingImg.create(recursive: true);
          for (final f in incomingImages) {
            await f.copy(p.join(stagingImg.path, p.basename(f.path)));
          }
        } catch (e) {
          try {
            await stagingImg.delete(recursive: true);
          } catch (_) {}
          rethrow;
        }

        final previousImg = Directory(appImageDir.path + '.previous');
        if (await previousImg.exists()) {
          try {
            await previousImg.delete(recursive: true);
          } catch (_) {}
        }
        await appImageDir.rename(previousImg.path);
        try {
          await stagingImg.rename(appImageDir.path);
        } catch (e) {
          // 换目录失败就把旧图换回去，本地还能照常用
          try {
            await previousImg.rename(appImageDir.path);
          } catch (_) {}
          rethrow;
        }
        try {
          await previousImg.delete(recursive: true);
        } catch (_) {}
      }
    }

    db.closeConnection();

    // 从这里开始连接是关着的，任何分支都必须把它重新打开，否则页面后续
    // 每次查询都会抛「Database has been closed」。
    final previous = File('$dbPath.previous');
    try {
      // 旧库的同名 -wal/-shm 必须清掉，否则新库会拿旧日志回放
      for (final suffix in const ['-wal', '-shm']) {
        final f = File('$dbPath$suffix');
        if (await f.exists()) {
          try {
            await f.delete();
          } catch (_) {}
        }
      }
      if (await previous.exists()) {
        try {
          await previous.delete();
        } catch (_) {}
      }
      final current = File(dbPath);
      if (await current.exists()) await current.rename(previous.path);
      try {
        await staging.rename(dbPath);
      } catch (e) {
        // 换库失败就把旧库放回去，至少还能接着用
        try {
          if (await previous.exists()) await previous.copy(dbPath);
        } catch (_) {}
        rethrow;
      }
    } catch (e) {
      // 库没换成，旧库还在：重开旧连接，把原始错误原样抛出去
      _tryReopen(db);
      rethrow;
    } finally {
      try {
        if (await staging.exists()) await staging.delete();
      } catch (_) {}
    }

    // 新库要能真的打开才算导入成功。打不开就整库回滚，
    // 不能留下一个「文件换了但连不上」的烂摊子。
    try {
      db.reopen(afterImport: true);
    } catch (e) {
      await _rollbackDatabase(db, dbPath, previous);
      throw Exception('备份里的库换上去后打不开，已回滚到原来的库：$e');
    }

    // 只有新库确认可用之后才删旧库，之前是先删再重开，重开失败就没退路了
    try {
      if (await previous.exists()) await previous.delete();
    } catch (_) {}

    // 库里引用了、但包和本地都没有的图：导入照常成功，界面提示用户
    final missing = <String>[];
    for (final n in referenced) {
      if (!await File(p.join(appImageDir.path, n)).exists()) missing.add(n);
    }
    return ImportResult(missingImages: missing);
  } finally {
    importingBackup = false;
    try {
      await tmp.delete(recursive: true);
    } catch (_) {}
  }
}

/// 连接关掉之后重开。失败不往上抛：这时候已经在异常路径上，
/// 再把重开的错抛出去只会盖掉真正的失败原因。
void _tryReopen(AppDb db) {
  try {
    db.reopen();
  } catch (_) {}
}

/// 新库换上去却打不开时的回滚：删掉坏库、把 .previous 换回来、重开旧连接。
Future<void> _rollbackDatabase(AppDb db, String dbPath, File previous) async {
  // 半开的连接要先关，否则 Windows 上文件删不掉、改名也会失败
  db.closeConnection();
  try {
    final bad = File(dbPath);
    if (await bad.exists()) await bad.delete();
  } catch (_) {}
  try {
    if (await previous.exists()) await previous.rename(dbPath);
  } catch (_) {}
  _tryReopen(db);
}
