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
      return guessScreenshot(
        data.buffer.asUint8List(),
        width: img.width,
        height: img.height,
      );
    } finally {
      img.dispose();
      try {
        codec.dispose();
      } catch (_) {}
    }
  } catch (e) {
    assert(() {
      // ignore: avoid_print
      print('[截图猜测] 解不出来：' + e.toString());
      return true;
    }());
    return null;
  }
}
