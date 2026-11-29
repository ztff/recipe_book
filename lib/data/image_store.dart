import 'dart:io';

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
