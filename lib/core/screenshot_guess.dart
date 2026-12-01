/// 猜一张图是不是手机截图，只用来**提醒**，不拦人（1.9.53）。
///
/// 为什么值得猜：这个 App 的封面是 16:9 的横条，一张手机截图塞进去，
/// 能留下的只有中段那一条——状态栏、底部 tab、半行字都会跟着进场。
/// 不是假想：演示数据里就有一道菜的封面是一张 App 截图，列表卡上能看见
/// 另一页的菜名印在汤面上。用户自己也未必知道"截图也能被选成封面"。
///
/// 判据三条，全中才算。宁可漏报也不冤报——误报一张好照片比漏掉一张
/// 截图烦人得多，所以每条都留了余量：
/// 1. **竖长比像手机屏**：宽/高 ≤ 0.50。19.5:9 与 20:9 的屏是 0.45、
///    21:9 是 0.43；而竖拍照片的 9:16 是 0.5625，标准 3:4 是 0.75，
///    都落在门槛外。这一条几乎一个人就够，其余两条是防"截了图再裁过"。
/// 2. **顶栏是一条干净色带**：最上面 4% 的行里，≥85% 的像素落在本行
///    中位数 ±12 以内。状态栏那几个字只占几个点，不影响；而照片的天际线、
///    桌面边缘在整条宽度上很难这么平。
/// 3. **底栏同样干净**：系统手势条那一条同理。
///
/// 再加一道"整张图有大量横向平色"（≥35% 的相邻像素亮度差 ≤2）：截图里
/// 大块背景是同一个色值，照片再干净也有噪点和渐变。实测真截图 0.63~0.82，
/// 照片裁出来的封面只有 0.18。
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// 采样宽度：解图时直接缩到这个宽。64 列已经足够稳（一张 1080×2400 的
/// 整屏图缩完只有 142 行），再宽只是白费 CPU。
const int kScreenshotSampleWidth = 64;

/// 宽/高 落在这个值以内才算"像手机竖屏"。
const double kScreenshotMaxAspect = 0.50;

/// 顶栏 / 底栏里，落在本行中位数 ±[kScreenshotBandTolerance] 以内像素的最低占比。
///
/// 实测：真截图（1080×2400 的 App 整屏）顶栏 0.96、底栏 1.00；
/// 一张渐变或带天际线的竖图，同一条只有 0.27~0.44。中间空得很宽。
const double kScreenshotBandFlat = 0.80;

/// 色带"平"的容差（亮度级差）。
const int kScreenshotBandTolerance = 4;

/// 全图"横向平色"像素的最低占比。
const double kScreenshotFlat = 0.30;

/// 判定结果。字段都留着，测试可以直接断言"差在哪一条"。
class ScreenshotGuess {
  const ScreenshotGuess({
    required this.aspect,
    required this.topBandFlat,
    required this.bottomBandFlat,
    required this.flatRatio,
  });

  /// 宽 / 高。
  final double aspect;

  /// 顶栏落在中位数 ±[kScreenshotBandTolerance] 内的像素占比（1.0 = 完全一条平色）。
  final double topBandFlat;

  /// 底栏同上。
  final double bottomBandFlat;

  /// 全图横向平色像素占比。
  final double flatRatio;

  /// 三条都成立才算。
  bool get likely =>
      aspect <= kScreenshotMaxAspect &&
      topBandFlat >= kScreenshotBandFlat &&
      bottomBandFlat >= kScreenshotBandFlat &&
      flatRatio >= kScreenshotFlat;
}

/// 纯像素判定：喂一张缩略图（RGBA 逐行、无 padding）就能出结论。
///
/// [width]/[height] 是这张采样图的尺寸，比例与原图一致，竖长比直接用它算；
/// [rgba] 长度必须是 `width * height * 4`。
ScreenshotGuess? guessScreenshot(
  Uint8List rgba, {
  required int width,
  required int height,
}) {
  if (width < 8 || height < 8) return null;
  if (rgba.length < width * height * 4) return null;

  int lumaAt(int x, int y) {
    final i = (y * width + x) * 4;
    // 整数版 (0.299, 0.587, 0.114)
    return (rgba[i] * 77 + rgba[i + 1] * 150 + rgba[i + 2] * 29) >> 8;
  }

  /// 一条色带里"贴着中位数"的像素占比。用中位数而不是极差：
  /// 截图的状态栏里必然有几个字的深色像素，极差一测就是 150+。
  double bandFlat(int yFrom, int yTo) {
    final vals = <int>[];
    for (var y = yFrom; y < yTo; y++) {
      for (var x = 0; x < width; x++) {
        vals.add(lumaAt(x, y));
      }
    }
    if (vals.isEmpty) return 0;
    vals.sort();
    final med = vals[vals.length ~/ 2];
    var inside = 0;
    for (final v in vals) {
      if ((v - med).abs() <= kScreenshotBandTolerance) inside++;
    }
    return inside / vals.length;
  }

  // 顶/底各取 4% 的行，至少 2 行
  final edge = (height * 0.04).round().clamp(2, height ~/ 4);

  var flat = 0;
  var total = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 1; x < width; x++) {
      if ((lumaAt(x, y) - lumaAt(x - 1, y)).abs() <= 2) flat++;
      total++;
    }
  }

  return ScreenshotGuess(
    aspect: width / height,
    topBandFlat: bandFlat(0, edge),
    bottomBandFlat: bandFlat(height - edge, height),
    flatRatio: total == 0 ? 0 : flat / total,
  );
}

/// 读文件、缩到 [kScreenshotSampleWidth] 宽、出结论。解不出来就当不是截图。
Future<ScreenshotGuess?> guessScreenshotOfFile(File file) async {
  return _decodeSmall(file, (px, w, h) => guessScreenshot(px, width: w, height: h));
}

// ---------------------------------------------------------------------------
// 第二套判据：已经裁成 16:9 的**存量封面**（1.9.54）
// ---------------------------------------------------------------------------

/// 一张 16:9 的封面里，"像 UI 底色"的像素占比要过这条线。
///
/// 实测（64 宽采样）：从整屏截图裁出来的坏封面 0.43，老老实实拍的照片
/// 0.07，半张截图半张菜的 0.90。取 0.25，两边都有三倍以上的余量。
const double kCoverPaperLight = 0.25;

/// 同时还要"有一大片横向平色"：纸底是同一个色值，白瓷盘、白桌布会有深浅。
const double kCoverPaperFlat = 0.20;

/// 存下来的封面已经裁成 16:9 了，比例这条线索彻底没了——
/// 只能改看内容：一整片接近白色的中性色（App 自己的纸底）+ 大量横向平色。
/// 照片里很难同时满足这两条：白盘子有反光和阴影，浅色桌布也有纹理。
class CoverPatchGuess {
  const CoverPatchGuess({required this.lightRatio, required this.flatRatio});

  /// 近白中性色像素占比（三通道都 ≥ 228 且彼此相差 ≤ 18）。
  final double lightRatio;

  /// 横向平色像素占比（相邻像素三通道差都 ≤ 2）。
  final double flatRatio;

  bool get likely => lightRatio >= kCoverPaperLight && flatRatio >= kCoverPaperFlat;
}

/// 纯像素判定，给已裁好的封面用。[rgba] 长度必须是 `width * height * 4`。
CoverPatchGuess? guessCoverPatch(
  Uint8List rgba, {
  required int width,
  required int height,
}) {
  if (width < 8 || height < 8) return null;
  if (rgba.length < width * height * 4) return null;

  var light = 0;
  var flat = 0;
  var pairs = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      final r = rgba[i];
      final g = rgba[i + 1];
      final b = rgba[i + 2];
      final lo = r < g ? (r < b ? r : b) : (g < b ? g : b);
      final hi = r > g ? (r > b ? r : b) : (g > b ? g : b);
      if (lo >= 228 && hi - lo <= 18) light++;
      if (x > 0) {
        final j = i - 4;
        if ((r - rgba[j]).abs() <= 2 &&
            (g - rgba[j + 1]).abs() <= 2 &&
            (b - rgba[j + 2]).abs() <= 2) {
          flat++;
        }
        pairs++;
      }
    }
  }
  return CoverPatchGuess(
    lightRatio: light / (width * height),
    flatRatio: pairs == 0 ? 0 : flat / pairs,
  );
}

/// 读文件版本。[file] 是已经存好的封面（16:9）。
Future<CoverPatchGuess?> guessCoverPatchOfFile(File file) async {
  return _decodeSmall(file, (px, w, h) => guessCoverPatch(px, width: w, height: h));
}

/// 两个判据共用的一段：读字节 → 缩到 64 宽 → 取 RGBA。解不出来返回 null。
Future<T?> _decodeSmall<T>(
  File file,
  T? Function(Uint8List rgba, int width, int height) judge,
) async {
  try {
    final bytes = await file.readAsBytes();
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: kScreenshotSampleWidth,
    );
    final frame = await codec.getNextFrame();
    final img = frame.image;
    try {
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      return judge(data.buffer.asUint8List(), img.width, img.height);
    } finally {
      img.dispose();
      try {
        codec.dispose();
      } catch (_) {}
    }
  } catch (e) {
    assert(() {
      // ignore: avoid_print
      print('[封面猜测] 解不出来：' + e.toString());
      return true;
    }());
    return null;
  }
}
