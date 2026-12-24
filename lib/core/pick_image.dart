import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import 'image_tool.dart';
import 'paths.dart';

/// 封面「裁剪源」的长边。
///
/// 1.9.1 起封面不再一进来就裁成方块：同一张图既要给列表卡（16:9）看，
/// 也要给用户在一整张图上框范围。1400 在 1080 屏上铺到 970px 宽还有
/// 1.4 倍余量，裁完再降一档也够清晰。
const int kCoverCropSourceSide = 1400;

/// 老的方块封面边长。只给 1.8 期的一次性迁移用（`image_migrate.dart`），
/// 新图不再走这条路。
const int kCoverStoreSide = 800;

/// 选图并复制进应用私有目录，返回文件名（不含路径）。
///
/// [preserveSize] 为 true 时原样保存——识别文字要靠原始像素，
/// 缩过之后小字会糊。普通封面走缩略图。
/// [forStep] 为步骤配图：静态图等比缩到 [kStepMaxSide] 存 JPEG，不能像封面那样
/// 从中心裁方块，否则竖图上下内容直接没了；GIF / 动态 WebP 原样保留字节，不重编码。
Future<String?> pickAndStoreImage({
  bool fromCamera = false,
  File? prePicked,
  bool preserveSize = false,
  bool forStep = false,
}) async {
  if (prePicked != null) {
    return _store(prePicked, asCover: !preserveSize && !forStep, asStep: forStep);
  }
  String? srcPath;
  if (Platform.isAndroid || Platform.isIOS) {
    // 步骤图也不让 picker 预压缩：否则选中的 GIF / 动态 WebP 会先被转成静态 JPEG，
    // 后面再怎么判定都救不回来。静态图由 _store 里的原生缩图统一处理。
    final keepOriginal = preserveSize || forStep;
    final file = await ImagePicker().pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      // 长截图做文字识别时不能被压缩，否则字会被缩糊
      maxWidth: keepOriginal ? null : 1800,
      imageQuality: keepOriginal ? null : 85,
    );
    if (file == null) return null;
    srcPath = file.path;
  } else {
    final res = await FilePicker.pickFiles(
      dialogTitle: '选择菜谱图片',
      type: FileType.image,
    );
    if (res.isEmpty) return null;
    srcPath = res.first.path;
  }
  if (srcPath == null) return null;
  return _store(File(srcPath), asCover: !preserveSize && !forStep, asStep: forStep);
}

bool _matchesAscii(Uint8List bytes, int offset, String text) {
  if (offset < 0 || offset + text.length > bytes.length) return false;
  for (var i = 0; i < text.length; i++) {
    if (bytes[offset + i] != text.codeUnitAt(i)) return false;
  }
  return true;
}

int _u32le(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

/// 按文件内容判断是否动图，返回存储用扩展名；静态图返回 null。
///
/// 不看扩展名：链接导入的临时文件固定叫 `.jpg`，但字节可能是 GIF / WebP。
/// GIF 一律按动图原样保留（单帧 GIF 也走这条路，显示仍正常）；WebP 认
/// `VP8X` 的 animation 位或 `ANIM` / `ANMF` 块。
String? animatedImageExtFromBytes(Uint8List bytes) {
  if (bytes.length >= 6 &&
      (_matchesAscii(bytes, 0, 'GIF87a') || _matchesAscii(bytes, 0, 'GIF89a'))) {
    return '.gif';
  }
  if (bytes.length >= 12 &&
      _matchesAscii(bytes, 0, 'RIFF') &&
      _matchesAscii(bytes, 8, 'WEBP')) {
    var off = 12;
    while (off + 8 <= bytes.length) {
      final fourcc = String.fromCharCodes(bytes.sublist(off, off + 4));
      final size = _u32le(bytes, off + 4);
      if (fourcc == 'VP8X' &&
          off + 8 < bytes.length &&
          (bytes[off + 8] & 0x02) != 0) {
        return '.webp';
      }
      if (fourcc == 'ANIM' || fourcc == 'ANMF') return '.webp';
      final next = off + 8 + size + (size & 1);
      if (next <= off || next > bytes.length) break;
      off = next;
    }
  }
  return null;
}

const int _kAnimatedSniffBytes = 64 * 1024;

/// 文件级动图判定，只读文件头，避免为大图整份读入内存。
///
/// 同步实现：编辑页点图要当场决定菜单项，异步 IO 在 widget 测试和快速连点里
/// 还会带来一帧空窗。
String? animatedImageExtOfFile(File file) {
  RandomAccessFile? raf;
  try {
    raf = file.openSync();
    final length = raf.lengthSync();
    final n = length < _kAnimatedSniffBytes ? length : _kAnimatedSniffBytes;
    final head = raf.readSync(n);
    return animatedImageExtFromBytes(head);
  } catch (_) {
    return null;
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

/// 已有步骤图是否为动图（编辑页菜单与裁剪保护用）。
bool isAnimatedImageFile(File file) => animatedImageExtOfFile(file) != null;

/// 时间戳命名会撞车：同一毫秒里连存两张（一次选多张图、连着点两次）会
/// 直接覆盖前一张。落到磁盘前先探一下，重名就加 _1、_2。
@visibleForTesting
String uniqueImageName(String base, String ext) {
  final dir = appImageDir.path;
  var name = base + ext;
  var i = 1;
  while (File(p.join(dir, name)).existsSync()) {
    name = base + '_' + i.toString() + ext;
    i++;
  }
  return name;
}

Future<String?> _store(
  File source, {
  bool asCover = false,
  bool asStep = false,
}) async {
  final stamp = DateTime.now().millisecondsSinceEpoch.toString();
  // 步骤图必须带 step_ 前缀：图片迁移靠这个前缀区分「封面」和「步骤图」，
  // 漏了会被当成封面再裁一次方块。
  if (asStep) {
    // 动图先判再存：原生缩图 / JPEG 重编码只剩第一帧，必须原样复制字节。
    final animExt = animatedImageExtOfFile(source);
    if (animExt != null) {
      final animName = uniqueImageName('step_' + stamp, animExt);
      final animDest = p.join(appImageDir.path, animName);
      final animBytes = await source.readAsBytes();
      await File(animDest).writeAsBytes(animBytes, flush: true);
      debugPrint('animated step image stored: ' + animDest);
      return animName;
    }
    final name = uniqueImageName('step_' + stamp, '.jpg');
    if (imageToolAvailable) {
      final dest = p.join(appImageDir.path, name);
      final n = await shrinkToJpeg(source.path, dest, maxSide: kStepMaxSide);
      if (n != null) {
        debugPrint('step image stored: ' + dest);
        return name;
      }
      // 缩图失败就退回原样复制，下面按原扩展名存
    }
    final rawBytes = await source.readAsBytes();
    final rawExt =
        p.extension(source.path).isEmpty ? '.jpg' : p.extension(source.path).toLowerCase();
    final rawName = uniqueImageName('step_' + stamp, rawExt);
    await File(p.join(appImageDir.path, rawName)).writeAsBytes(rawBytes, flush: true);
    return rawName;
  }
  if (asCover && imageToolAvailable) {
    // 等比缩到长边 1400 存 JPEG：这是「裁剪源」，不是最终展示的图。
    // 以前这里裁成 800 方图，用户进裁剪页只能在一张方图里框，横构图
    // （整桌菜、长条烧腊）的左右两端根本框不到，列表里永远只剩中间一块。
    final name = uniqueImageName(stamp, '.jpg');
    final dest = p.join(appImageDir.path, name);
    final n = await shrinkToJpeg(
      source.path,
      dest,
      maxSide: kCoverCropSourceSide,
    );
    if (n != null) {
      debugPrint('cover source stored: ' + dest);
      return name;
    }
    // 缩图失败就退回原样复制
  }
  final bytes = await source.readAsBytes();
  final ext = p.extension(source.path).isEmpty ? '.jpg' : p.extension(source.path).toLowerCase();
  final name = uniqueImageName(stamp, ext);
  final dest = File(p.join(appImageDir.path, name));
  await dest.writeAsBytes(bytes, flush: true);
  debugPrint('image stored: ' + dest.path);
  return name;
}

/// 把网络下载来的图片字节存成封面 / 步骤图（1.9.128 链接导入用）。
///
/// 落临时文件后走 [pickAndStoreImage] 同一条链：封面缩到 1400 当裁剪源、
/// 步骤图缩到 1600 存 JPEG；桌面端没有原生缩图就直接原样保存。
/// 临时文件用完即删；存失败返回 null（调用方跳过这张图）。
Future<String?> storeImageBytes(Uint8List bytes, {bool forStep = false}) async {
  if (bytes.isEmpty) return null;
  final tmp = File(
    p.join(
      Directory.systemTemp.path,
      'net_' +
          DateTime.now().microsecondsSinceEpoch.toString() +
          (forStep ? '_step.jpg' : '_cover.jpg'),
    ),
  );
  try {
    await tmp.writeAsBytes(bytes, flush: true);
    return await pickAndStoreImage(prePicked: tmp, forStep: forStep);
  } catch (_) {
    return null;
  } finally {
    try {
      if (tmp.existsSync()) tmp.deleteSync();
    } catch (_) {}
  }
}

/// 删除不再引用的图片文件（忽略错误）。
Future<void> deleteImageQuietly(String? fileName) async {
  if (fileName == null || fileName.isEmpty) return;
  try {
    final f = File(imageFullPath(fileName));
    if (await f.exists()) await f.delete();
  } catch (_) {}
}
