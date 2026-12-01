import 'dart:convert';
import 'dart:io';

import 'package:recipe_book/core/paths.dart';

/// 1×1 PNG（透明）。测试里当"一张真图"用，只关心文件在不在。
const _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

/// 在当前的图片目录里写一张真图，返回文件名。
///
/// 1.9.46 起 `hasCoverImage()` 会真的 stat 文件——只写 `imagePath: 'fake.jpg'`
/// 在运行时等于"文件名还在、图没了"，而那正是这版要修的坏状态。所以凡是
/// "这道菜有封面"的测试，都得把文件造出来。
///
/// 调用前必须先设好 `appImageDir`（各测试自己的临时目录）。
String writeTestCover([String name = 'cover.png']) {
  final f = File('${appImageDir.path}${Platform.pathSeparator}$name');
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(base64Decode(_onePixelPng));
  return name;
}
