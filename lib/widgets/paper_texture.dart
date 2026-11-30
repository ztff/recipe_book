import 'dart:math' as math;
import 'dart:ui' as ui;

import '../platform/material_bridge.dart';

/// 页面底纹：暖纸色 + 3% 纸纹（1.8.92 / 框架 §9「一处纸纹」）。
///
/// 全站底色原来是纯色 `#FFFCF8`，大屏上看起来像一张塑料膜；铺一层极浅的
/// 噪点之后才有"纸"的颗粒感。做法是不打包图片：按 2.5px 的网格撒点、
/// 位置由固定种子决定，所以每次画出来都一样（不会闪），也不会随字号/主题
/// 刷新而变。点本身透明度 3%，只够让人"觉得有东西"，看不出点点。
///
/// 只铺在页面底色上：卡片、弹层、顶栏都是不透明色，压在它上面仍然是纯色，
/// 满足"卡片保持纯净"。
class PaperTexture extends StatefulWidget {
  const PaperTexture({super.key});

  @override
  State<PaperTexture> createState() => _PaperTextureState();
}

class _PaperTextureState extends State<PaperTexture> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surface,
      child: CustomPaint(
        painter: _PaperPainter(
          // 浅色主题用墨色点、深色主题用暖白点，都是 3% 透明度。
          color: scheme.onSurface.withValues(alpha: 0.03),
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _PaperPainter extends CustomPainter {
  _PaperPainter({required this.color});

  final Color color;

  /// 点阵只跟画布尺寸有关，按尺寸缓存：切 tab、翻页重建画笔时不用重算。
  static final Map<(int, int), List<Offset>> _cache = {};

  static const double _step = 2.5;

  /// 网格里每一格出现的概率。0.35 时整片看起来均匀，不会有明显的格纹。
  static const double _density = 0.35;

  static List<Offset> _pointsFor(Size size) {
    final key = (size.width.round(), size.height.round());
    final cached = _cache[key];
    if (cached != null) return cached;
    final rnd = math.Random(7);
    final points = <Offset>[];
    for (var y = 0.0; y < size.height; y += _step) {
      for (var x = 0.0; x < size.width; x += _step) {
        if (rnd.nextDouble() < _density) points.add(Offset(x, y));
      }
    }
    if (_cache.length > 8) _cache.clear();
    _cache[key] = points;
    return points;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    canvas.drawPoints(ui.PointMode.points, _pointsFor(size), paint);
  }

  @override
  bool shouldRepaint(_PaperPainter old) => old.color != color;
}
