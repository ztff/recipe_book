import '../core/design_tokens.dart';
import '../platform/material_bridge.dart';

/// 菜系色章（1.9.83）。
///
/// 为什么需要它：首页 8 道菜只有 1 张封面，没图的菜在列表里退化成「菜名 + 一行灰字」，
/// 一屏扫下去全是同一个颜色的字——不是难看，是没有"节奏"。图册那边有照片撑着，
/// 目录这边只有字。
///
/// 一颗 40 的方章放行首，颜色只按菜系来，一道菜一枚字：不改行高、不占更多地方，
/// 但一屏里会出现三四个不同的色点，眼睛有了落点。
///
/// 三条规矩：
/// 1. **只标识菜系，不是动作色**。焦糖仍然只给"要你按的那一个"（1.9.61）。
/// 2. 尺寸固定 40，**不跟字号缩放**——它是图标，不是文字。135% 下行高会涨，它不涨。
/// 3. 同一个菜系永远同一个色：色相写死在 [_hues] 里，明度/饱和按深浅主题各算一套，
///    不取封面、不随机，所以测试里能断言"同菜系同色"。
class DishGlyph extends StatelessWidget {
  const DishGlyph({super.key, required this.name, required this.cuisine});

  final String name;
  final String cuisine;

  /// 一枚方章的边长。40 是"比菜名 20 号字高一行多一点"，和行高对齐刚好。
  static const double size = 40;

  /// 菜系 → 色相（度）。只调色相，明度饱和统一算，这样六种颜色的"重量"是一样的，
  /// 不会出现"川菜特别跳、粤菜看不见"。
  ///
  /// 川/湘都是红，拉开到 8 / 330 让它们分得开；粤走墨绿、江浙走青蓝、
  /// 家常走赭石、汤羹走橄榄，剩下的（含空）走中性。
  ///
  /// 1.9.83 首拍改过一版：原来汤羹 45 / 家常 32 只差 13°、明度又都是 0.16，
  /// 135% 深色下三枚全是同一个暗橄榄，站成一条"贴纸墙"——色相差不够就是白做。
  /// 现在每个菜系**各自带一个明度**（隔两个色相还能靠深浅分开），饱和从 .30
  /// 提到 .42，压深色卡片底（#282119）上才看得出是哪一档。
  static const Map<String, (double, double)> _tones = {
    '川菜': (8, 0.20),
    '川': (8, 0.20),
    '湘菜': (330, 0.22),
    '湘': (330, 0.22),
    '粤菜': (150, 0.20),
    '粤': (150, 0.20),
    '江浙': (205, 0.22),
    '浙': (205, 0.22),
    '家常': (30, 0.24),
    '汤羹': (52, 0.30),
    '汤': (52, 0.30),
  };

  /// 取不到菜系时的中性色：低饱和、跟卡片底一个调子，不制造第七种颜色。
  static const (double, double) _neutralTone = (30, 0.22);

  (double, double) get _tone => _tones[cuisine.trim()] ?? _neutralTone;

  double get _hue => _tone.$1;

  double get _light => _tone.$2;

  bool get _isNeutral => !_tones.containsKey(cuisine.trim());

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    // 深色：压在卡片底（#282119）上面一点，比底色亮一档但不发光；
    // 浅色：同一色相翻成 0.90 的淡底，深浅两侧都是"同一枚章"。
    final hsl = HSLColor.fromAHSL(
      1,
      _hue,
      _isNeutral ? 0.07 : (dark ? 0.42 : 0.24),
      dark ? _light : 0.90,
    );
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: hsl.toColor(),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      // 1.9.114：这枚章只是装饰——首字和后面的菜名是同一个词。
      // 卡片整块的语义靠子节点合并（去掉卡片自己的 label 之后），
      // 不排掉的话读屏会先念一个孤零零的「红」，再念「红烧排骨」。
      child: ExcludeSemantics(
        child: Text(
          _initial(name),
          maxLines: 1,
          style: TextStyle(
            fontSize: AppType.title,
            height: 1,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface.withValues(alpha: 0.78),
          ),
        ),
      ),
    );
  }

  /// 菜名首字。`characters` 不是每个环境都有，按 runes 取第一个码点，
  /// 遇到 emoji / 生僻字也不会把半个字切出来。
  static String _initial(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '·';
    final first = trimmed.runes.first;
    return String.fromCharCode(first);
  }

  /// 同一份菜系色，放大成一整块版面时用（1.9.84 的 16:9 占位卡）。
  ///
  /// 深浅两套参数必须分开算，不能只翻明度：
  /// - 深色 `.20 / .36`：颜色要在 `#14100C` 上真的浮出来，否则像"图没加载"；
  /// - 浅色 `.87 / .30`：`.93` 的淡底和纸面 `#F3EADF` 几乎同色，色卡只剩一圈圆角，
  ///   等于没画。压到 .87 才看得出这是"一块有颜色的地方"。
  static Color fillOf(ColorScheme scheme, String cuisine) {
    final tone = _toneOf(cuisine);
    final dark = scheme.brightness == Brightness.dark;
    final neutral = !_tones.containsKey(cuisine.trim());
    return HSLColor.fromAHSL(
      1,
      tone.$1,
      neutral ? 0.07 : (dark ? 0.36 : 0.30),
      dark ? 0.20 : 0.87,
    ).toColor();
  }

  /// 色相落在哪一档，给测试用：同菜系必须同值。
  @visibleForTesting
  static double hueOf(String cuisine) => _toneOf(cuisine).$1;

  static (double, double) _toneOf(String cuisine) =>
      _tones[cuisine.trim()] ?? _neutralTone;
}
