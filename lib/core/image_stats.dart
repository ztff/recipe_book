import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

/// 判断一张图是不是「一片空白」：缩到 32 宽后算亮度标准差，几乎不变就算。
///
/// 自动框常框到长截图顶部的留白，裁出来就是一张纯白（深色底上则是纯黑）的图，
/// 亮度标准差接近 0；真照片哪怕很淡也有几十。1.9.93 用它把这种图挡在复核页外面——
/// 与其给一张白块占着「封面」，不如老实显示「无图 / 框选」。
///
/// 读不出来时返回 false：宁可留一张难看的图，也别因为统计失败把用户的图丢了。
Future<bool> isBlankImage(File file, {double maxStdDev = 10}) async {
  ui.Codec? codec;
  ui.Image? img;
  try {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return false;
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (int w, int h) {
        const tw = 32;
        final th = (h * tw / math.max(w, 1)).round().clamp(1, 4096);
        return ui.TargetImageSize(width: tw, height: th);
      },
    );
    img = (await codec.getNextFrame()).image;
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return false;
    final px = data.buffer.asUint8List();
    final n = px.length ~/ 4;
    if (n == 0) return true;
    var sum = 0.0;
    var sumSq = 0.0;
    for (var i = 0; i < n; i++) {
      final o = i * 4;
      // 透明像素按黑算：整张透明同样等于"没有内容"
      final a = px[o + 3] / 255.0;
      final luma =
          (0.299 * px[o] + 0.587 * px[o + 1] + 0.114 * px[o + 2]) * a;
      sum += luma;
      sumSq += luma * luma;
    }
    final mean = sum / n;
    final variance = math.max(0.0, sumSq / n - mean * mean);
    return math.sqrt(variance) <= maxStdDev;
  } catch (_) {
    return false;
  } finally {
    img?.dispose();
    try {
      codec?.dispose();
    } catch (_) {}
  }
}
