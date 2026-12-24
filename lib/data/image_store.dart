import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/paths.dart';

/// 图片文件的唯一出口。
///
/// 1.7.50 起，业务页不再自己 `File(imageFullPath(...))` 做增删改：
/// 路径怎么拼、删不掉怎么办、临时文件什么时候清，全在这里。
/// 以后要把图片换成子目录分桶、加加密或改格式，只动这一个文件。
/// `test/ui_storage_guard_test.dart` 会拦住页面里重新出现写文件操作。
///
/// 只读展示仍用 [imageFile] 拿 `File` 给 `Image.file`。
File imageFile(String name) => File(imageFullPath(name));

bool imageExists(String name) => imageFile(name).existsSync();

/// 这道菜到底有没有一张**读得出来**的封面（1.9.46）。
///
/// 1.9.45 及以前到处写的是 `path != null && path.isNotEmpty`——只判字符串，
/// 不判文件。恢复备份、清缓存、换机、孤儿清理误伤，任何一种都会让路径还在、
/// 文件没了，于是：
/// - 列表里它仍占一张 300dp 的大图卡，图区是一块灰底 + 一个碗；
/// - 今日卡无图却仍走"图上叠字"，白字压在浅灰上；
/// - 详情页头图也是同款灰块。
///
/// 也就是说**最难看的那种状态，恰好是"文件名还在、图没了"**。现在统一从这一个
/// 出口判断，读不出来就按"没有封面"处理：列表退成清单行、今日卡换纸面版。
bool hasCoverImage(String? path) =>
    path != null && path.isNotEmpty && imageExists(path);

/// 删一张图。删不掉不抛：这是收尾动作，最坏留个孤儿文件，
/// 下次启动的孤儿清理会带走。
void deleteImage(String? name) {
  if (name == null || name.isEmpty) return;
  try {
    imageFile(name).deleteSync();
  } catch (_) {
    // 文件本来就不在 / 被占用：都不影响界面已经拿掉这张图
  }
}

/// 删多张。给「整批重裁后清旧的」这类场景用。
void deleteImages(Iterable<String?> names) {
  for (final n in names) {
    deleteImage(n);
  }
}

/// 裁剪/转码失败时的兜底：临时文件顶替成正式文件名，图不能丢。
void promoteTempImage(String tempPath, String name) {
  try {
    File(tempPath).renameSync(imageFullPath(name));
  } catch (_) {
    // 顶替失败就保持原样：调用方已经把正式文件名返回出去了，
    // 最坏是这张图读不到，不会丢别的数据
  }
}

/// 清掉图片目录里的所有文件（重置示例 / 清空数据用）。
/// 返回删掉的数量；单个删不掉就跳过，不影响整批。
Future<int> clearAllImages() async {
  var n = 0;
  try {
    if (!await appImageDir.exists()) return 0;
    for (final f in appImageDir.listSync().whereType<File>()) {
      try {
        await f.delete();
        n++;
      } catch (_) {}
    }
  } catch (_) {}
  return n;
}

/// 清临时文件（裁剪中间产物 .tmp.png）。
void deleteTempFile(String path) {
  try {
    File(path).deleteSync();
  } catch (_) {}
}

/// 图片目录里的临时残留：点开头的隐藏文件，或含 `.tmp.` 的中间产物。
bool isTempImageName(String base) =>
    base.startsWith('.') || base.contains('.tmp.');

/// 图片目录占用统计（1.9.151）。
///
/// 口径和 [runOrphanCleanup]（core/image_migrate.dart）一致：
/// - 被引用：文件名在当前 `recipes.image_path` / `steps.image_path` 里；
/// - 孤儿：没被引用、也不是临时文件；
/// - 临时残留：点开头或含 `.tmp.`；
/// - 引用集为空时只允许清理临时文件，正常图一律算「受保护」不算可清理。
class ImageStorageStats {
  const ImageStorageStats({
    required this.dirExists,
    required this.totalFiles,
    required this.totalBytes,
    required this.referencedFiles,
    required this.referencedBytes,
    required this.orphanFiles,
    required this.orphanBytes,
    required this.tempFiles,
    required this.tempBytes,
    required this.referencesEmpty,
  });

  final bool dirExists;
  final int totalFiles;
  final int totalBytes;
  final int referencedFiles;
  final int referencedBytes;
  final int orphanFiles;
  final int orphanBytes;
  final int tempFiles;
  final int tempBytes;

  /// 数据库里一条图片引用都没有（可能是刚清空、或读库异常）。
  final bool referencesEmpty;

  /// 按现有清理规则真正能删掉的文件数与字节数。
  int get reclaimableFiles =>
      referencesEmpty ? tempFiles : orphanFiles + tempFiles;
  int get reclaimableBytes =>
      referencesEmpty ? tempBytes : orphanBytes + tempBytes;

  /// 因为引用集为空而受到保护、不敢删的正常文件数。
  int get protectedFiles => referencesEmpty ? orphanFiles : 0;
  int get protectedBytes => referencesEmpty ? orphanBytes : 0;
}

/// 扫描 [appImageDir] 并与当前引用集对账。同步读目录；图片目录一般只有
/// 几十到几百个文件，页面进入时扫一次即可。
ImageStorageStats scanImageStorage(Set<String> referenced) {
  final refsEmpty = referenced.isEmpty;
  final dir = appImageDir;
  if (!dir.existsSync()) {
    return ImageStorageStats(
      dirExists: false,
      totalFiles: 0,
      totalBytes: 0,
      referencedFiles: 0,
      referencedBytes: 0,
      orphanFiles: 0,
      orphanBytes: 0,
      tempFiles: 0,
      tempBytes: 0,
      referencesEmpty: refsEmpty,
    );
  }
  var totalFiles = 0;
  var totalBytes = 0;
  var referencedFiles = 0;
  var referencedBytes = 0;
  var orphanFiles = 0;
  var orphanBytes = 0;
  var tempFiles = 0;
  var tempBytes = 0;
  try {
    for (final entity in dir.listSync()) {
      if (entity is! File) continue;
      var size = 0;
      try {
        size = entity.lengthSync();
      } catch (_) {}
      final base = p.basename(entity.path);
      totalFiles++;
      totalBytes += size;
      if (referenced.contains(base)) {
        referencedFiles++;
        referencedBytes += size;
      } else if (isTempImageName(base)) {
        tempFiles++;
        tempBytes += size;
      } else {
        orphanFiles++;
        orphanBytes += size;
      }
    }
  } catch (_) {
    // 目录读一半失败：返回已经扫到的部分，不把设置页抛崩。
  }
  return ImageStorageStats(
    dirExists: true,
    totalFiles: totalFiles,
    totalBytes: totalBytes,
    referencedFiles: referencedFiles,
    referencedBytes: referencedBytes,
    orphanFiles: orphanFiles,
    orphanBytes: orphanBytes,
    tempFiles: tempFiles,
    tempBytes: tempBytes,
    referencesEmpty: refsEmpty,
  );
}
