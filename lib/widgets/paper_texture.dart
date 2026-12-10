import 'dart:math' as math;
import 'dart:ui' as ui;

import '../platform/material_bridge.dart';

/// 页面底纹：暖纸色 + 纸纤维（1.8.95 重做，框架 §9「一处纸纹」）。
///
/// 1.8.92 那版是按 2.5px 网格撒 3% 的点，远看是均匀噪点、近看还是"点点"；
/// 1080 宽的手机上要撒十几万个点，既不像纸也不便宜。这版换成一张
/// `shaders/paper.frag`：横向拉长的值噪声当纸浆纤维，再叠一层极低频的
/// 厚薄不均。全静态——shader 里没有任何时间 uniform，所以每次画出来一模一样，
/// 不会闪，也不违反 §8「不做循环动画」。
///
/// 加载失败（测试环境没有 shader bundle、或个别机型不支持）就静默退回
/// 1.8.92 的点阵画家，界面不会因此变空。
class PaperTexture extends StatefulWidget {
  const PaperTexture({super.key, this.showFiber = true});

  /// 要不要画纤维（1.9.120 · U19a）。
  ///
  /// 纯黑纸上不画：那层纤维是 4% 的墨色/暖白，压在 `#000000` 上不会读成
  /// "纸有厚度"，只会被看成一层灰噪点——把好不容易黑下去的画面弄脏。
  /// 底色照旧由本组件铺（不然纯黑页会露出 Scaffold 的透明）。
  final bool showFiber;

  @override
  State<PaperTexture> createState() => _PaperTextureState();
}

class _PaperTextureState extends State<PaperTexture> {
  /// 进程内只编译一次；第二次进页面直接用。
  static ui.FragmentProgram? _program;
  static bool _broken = false;

  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_broken) return;
    try {
      _program ??= await ui.FragmentProgram.fromAsset('shaders/paper.frag');
      if (!mounted) return;
      setState(() => _shader = _program!.fragmentShader());
    } catch (_) {
      // 拿不到就退回点阵，不让底纹变成纯色；标记一下，别每次重建都再试。
      _broken = true;
      if (mounted) setState(() => _shader = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shader = _shader;
    return ColoredBox(
      color: scheme.surface,
      child: !widget.showFiber
          ? const SizedBox.expand()
          : CustomPaint(
              painter: shader == null
                  ? _PaperPainter(
                      // 浅色主题用墨色点、深色主题用暖白点，都是 3% 透明度。
                      color: scheme.onSurface.withValues(alpha: 0.03),
                    )
                  : _PaperFiberPainter(
                      shader: shader,
                      ink: scheme.onSurface,
                      pixelRatio: MediaQuery.devicePixelRatioOf(context),
                    ),
              size: Size.infinite,
            ),
    );
  }
}

/// 纸纤维：一个全屏 rect，交给 shader 算（一次 draw call）。
class _PaperFiberPainter extends CustomPainter {
  _PaperFiberPainter({
    required this.shader,
    required this.ink,
    required this.pixelRatio,
  });

  final ui.FragmentShader shader;
  final Color ink;
  final double pixelRatio;

  /// 墨色最多落 3.5%——跟 1.8.92 的 3% 点同量级，但它是连续的纤维面，
  /// 所以不显得"点点"，只让人觉得纸有厚度。
  static const double _strength = 0.040;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // FlutterFragCoord 是物理像素，尺寸也按物理像素给，纤维粗细才不随 DPR 变。
    shader.setFloat(0, size.width * pixelRatio);
    shader.setFloat(1, size.height * pixelRatio);
    shader.setFloat(2, ink.r);
    shader.setFloat(3, ink.g);
    shader.setFloat(4, ink.b);
    shader.setFloat(5, _strength);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_PaperFiberPainter old) =>
      old.ink != ink || old.pixelRatio != pixelRatio;
}

/// 1.8.92 的点阵纸纹，现在只当 shader 不可用时的兜底。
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
