import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../core/paths.dart';
import 'db.dart';

/// 打包数据库 + 图片成一个 zip，返回目标路径。
///
/// 只打数据库里真正引用到的图片，和自动备份保持一致；目录里删菜谱留下的
/// 孤儿文件不再混进去。
Future<String> exportBackup(AppDb db, String destPath) async {
  final encoder = ZipFileEncoder();
  encoder.create(destPath);
  final dbPath = db.dbFilePath;
  if (dbPath != null) {
    final f = File(dbPath);
    if (await f.exists()) await encoder.addFile(f, 'recipe_book.sqlite');
  }
  final used = db.referencedImages();
  if (await appImageDir.exists()) {
    for (final f in appImageDir.listSync().whereType<File>()) {
      final base = p.basename(f.path);
      if (!used.contains(base)) continue;
      await encoder.addFile(f, 'images/' + base);
    }
  }
  await encoder.close();
  return destPath;
}

/// 解包覆盖本地库。导入完连接会自己重开，页面不用重启就能看到新数据。
///
/// 顺序是：先把备份里的库落到同目录临时文件并试打开 → 换图片 → 关连接、
/// 换库文件、重开。前面任何一步失败，旧库都还是完整的。
Future<void> importBackup(File zipFile, AppDb db) async {
  final tmp = await Directory.systemTemp.createTemp('rb_backup');
  try {
    await extractFileToDisk(zipFile.path, tmp.path);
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
    // 不能等到覆盖完才发现打不开。
    final probe = sqlite3.open(staging.path);
    try {
      probe.select('SELECT COUNT(*) FROM recipes');
    } catch (e) {
      throw Exception('备份里的数据库打不开：' + e.toString());
    } finally {
      probe.close();
    }

    // 换图片：这一步失败时库还没动，用户仍能用旧数据
    final imgSrc = Directory(p.join(tmp.path, 'images'));
    if (await imgSrc.exists()) {
      await appImageDir.create(recursive: true);
      for (final f in appImageDir.listSync().whereType<File>()) {
        try {
          await f.delete();
        } catch (_) {}
      }
      for (final f in imgSrc.listSync().whereType<File>()) {
        await f.copy(p.join(appImageDir.path, p.basename(f.path)));
      }
    }

    db.closeConnection();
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
      final previous = File('$dbPath.previous');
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
      if (await previous.exists()) {
        try {
          await previous.delete();
        } catch (_) {}
      }
    } finally {
      try {
        if (await staging.exists()) await staging.delete();
      } catch (_) {}
      db.reopen();
    }
  } finally {
    try {
      await tmp.delete(recursive: true);
    } catch (_) {}
  }
}
