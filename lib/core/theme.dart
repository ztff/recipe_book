import 'package:material_3_expressive/material_3_expressive.dart';

import '../platform/material_bridge.dart';

import 'design_tokens.dart';

/// 可选主题色（顺序即设置页里的排列顺序，索引会被持久化）。
const kSeedColors = <(Color, String)>[
  (Color(0xFFD2601A), '葱油橙'),
  (Color(0xFF3F7D4E), '青蔬绿'),
  (Color(0xFF2C6E9B), '海盐蓝'),
  (Color(0xFF7B5EA7), '紫苏紫'),
  (Color(0xFFB03A2E), '辣子红'),
  (Color(0xFF2F8A86), '青瓷青'),
];

/// M3E 的 15 档排版（baseline）和 15 档强调排版（emphasized）。
///
/// 1.7.45 起页面里的 `Text` 也吃这一套：`ThemeData.textTheme` 直接由
/// [appTypeScale] 生成，M3E 组件内部用的是同一批 token，两边字号/行高/字重
/// 不再各说各话（此前 Material 侧走的是 Flutter 自带的 Typography）。
final M3ETypeScale appTypeScale = M3ETypeScale.baseline();
final M3ETypeScale appTypeScaleEmphasized = M3ETypeScale.emphasized();

/// 取一档「强调」排版：标题、关键数字用它，而不是随手写 `fontWeight: w600`
/// ——w600 不在 M3 那 30 档里。颜色不在这里定，由调用点 `copyWith` 或继承。
TextStyle appTypeEmphasized(M3ETypeRole role) =>
    appTypeScaleEmphasized.roleStyle(role);

/// 强调色：种子真的决定它（1.9.120 · U17 路线 A）。
///
/// 1.9.120 之前这里是一对写死的焦糖（`#B0561F` / `#F0A46A`）：外观页点六个色点，
/// 圆点里的勾会动，页面一动不动。当时的注释写的是"换种子是暖色的深度不同，
/// 不是整个 App 换个色系"——那句话在源码里成立，在界面上看不出来，
/// 所以它跟"主题色坏了"是同一件事。
///
/// 现在种子真的决定强调色，但只让它决定**色相**：饱和度收进 `[0.52, 0.64]`，
/// 明度则不是取一个固定值，而是按**相对亮度**二分求解——浅色收到 `.16`、
/// 深色 `.46`（正是原来那对焦糖的量级）。
///
/// 为什么不用固定的 HSL 明度：同样的 `.42`，橙色的相对亮度是 0.16，绿色是
/// 0.28——绿种子上的白字只有 3.08:1，过不了正文那道线，而且六个色点会有
/// "一重一轻"。按相对亮度钳制之后，六支强调色的**视觉重量**与对比度一致，
/// 色相才是唯一在变的东西。
///
/// 不变的：强调色的**配额**仍然是一屏最多 2 处（`ui-framework` §3）；
/// `primaryContainer` / `secondaryContainer` 仍然是墨色容器，选中态永远不用强调色。
Color appAccentColor(Brightness brightness, Color seed) {
  final raw = HSLColor.fromColor(seed);
  // 1.9.124（U19b）：洋红带往红侧拉 20°。
  //
  // 系统壁纸上很容易落进 300–330°（洋红），而这一带在暖纸上最难看：明度被
  // 下面那段二分拉到 0.16 之后，它变成一块"粉得发亮"的标记，和纸温完全不搭
  // （实测系统粉落地 = #B73AA8，是全十一色里唯一跳出来的那一支）。
  // 手选六色的色相是 25 / 145 / 205 / 270 / 6 / 177，没有一支落在这段区间，
  // 所以这条只对动态取色生效，等于给系统色加的一道保险，不动已有观感。
  final hue = raw.hue >= 300 && raw.hue <= 330 ? raw.hue - 20 : raw.hue;
  final hsl = raw.withHue(hue);
  final lit = hsl.saturation.clamp(0.52, 0.64).toDouble();
  // 浅色 0.16 / 深色 0.46：1.9.120 之前那对焦糖（#B0561F / #F0A46A）的
  // 实测相对亮度，也就是这几年一直在用的重量。
  final target = brightness == Brightness.light ? 0.16 : 0.46;
  var lo = 0.0;
  var hi = 1.0;
  var out = hsl.withSaturation(lit).withLightness(0.42).toColor();
  // 24 次二分 = 明度精度 6e-8，远小于 8 位色深的量化步长。
  for (var i = 0; i < 24; i++) {
    final mid = (lo + hi) / 2;
    out = hsl.withSaturation(lit).withLightness(mid).toColor();
    if (out.computeLuminance() > target) {
      hi = mid;
    } else {
      lo = mid;
    }
  }
  return out;
}

/// 强调色上的字：浅色用纸白，深色用同一色相压到极暗。
///
/// 对比度：浅色 `.42` 底 + 纸白 ≈ 5.2:1，深色 `.70` 底 + `.13` 暗字 ≈ 6.7:1，
/// 都过正文 4.5:1 那道线（`color_contrast_test.dart` 覆盖）。
Color appOnAccentColor(Brightness brightness, Color seed) {
  if (brightness == Brightness.light) return const Color(0xFFFFF8F2);
  final hsl = HSLColor.fromColor(seed);
  return hsl.withSaturation(0.55).withLightness(0.13).toColor();
}

/// 手工校准的角色色（1.8.7「质感」轮，1.9.120 把强调色交还给种子）。
///
/// 起因：`fromSeed` + expressive 变体会把一颗橙色种子摊成好几套互不相干的
/// 色相——FAB 是淡紫（primaryContainer）、选中的胶囊是浅绿
/// （secondaryContainer）、主色是橙，一屏三种颜色各说各话，看着像素材拼的。
///
/// 这里只覆盖真正决定观感的那十几个角色，收敛成「暖白纸面 + 墨色字 +
/// 一支强调色」：纸面留一点点暖，卡片比纸面更白，强调实底（FAB、选中的
/// 胶囊、做过几次那个小标）一律走墨色，全屏饱和色只剩下主操作那一处。
///
/// 纸面与墨色**不跟种子走**（它们的值经过 1.8.7 一整轮对比度校准，
/// 跟着种子漂会把深色下的 4.5:1 全部打乱）；跟种子走的是强调色一支，
/// 见 [appAccentColor]。
/// 纸面一族（1.9.120 · U19a 抽出来）。
///
/// 抽出来的理由：纯黑是**第四种纸**，而纸面一共有六档 surface + 墨 + 两档线，
/// 全挤在 `copyWith` 里做三目运算的话，"深色且纯黑"要写成三层嵌套，
/// 改一次要看半天。这里把三套纸做成数据。
class _Paper {
  const _Paper({
    required this.surface,
    required this.lowest,
    required this.low,
    required this.container,
    required this.high,
    required this.highest,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.outline,
    required this.outlineVariant,
  });

  final Color surface;
  final Color lowest;
  final Color low;
  final Color container;
  final Color high;
  final Color highest;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color outline;
  final Color outlineVariant;

  /// 暖白纸（浅色，1.8.7 校准）。
  static const warm = _Paper(
    surface: Color(0xFFFFFCF8),
    lowest: Color(0xFFFFFFFF),
    low: Color(0xFFFBF6F0),
    container: Color(0xFFF7F1E9),
    high: Color(0xFFF2EAE1),
    highest: Color(0xFFECE2D7),
    onSurface: Color(0xFF241A13),
    onSurfaceVariant: Color(0xFF7A6A5C),
    outline: Color(0xFFB3A093),
    outlineVariant: Color(0xFFE5D8CA),
  );

  /// 暖褐纸（深色，1.8.7 校准）。
  static const warmDark = _Paper(
    surface: Color(0xFF14100C),
    lowest: Color(0xFF0E0B08),
    low: Color(0xFF1B1612),
    container: Color(0xFF201A15),
    high: Color(0xFF282119),
    highest: Color(0xFF302820),
    onSurface: Color(0xFFF3EADF),
    onSurfaceVariant: Color(0xFFAC9B8B),
    outline: Color(0xFF6F5F51),
    outlineVariant: Color(0xFF3B322A),
  );

  /// 纯黑纸（1.9.120 · U19a）。
  ///
  /// 只有深色有这一套：底是**真黑** `#000000`（OLED 上不发光），卡片抬到 `#17140F`。
  /// 抬升幅度比暖褐纸大——暖褐纸底本身就有 8% 的亮度，卡片只高两档就分得开；
  /// 黑底上若只抬到 `#0F`，对比度约 1.05:1，等于没分。`#17140F` 对黑约 1.12:1，
  /// 再加上那根 `outlineVariant` 描边，边界才读得出来。
  ///
  /// 色相仍是暖褐（R>G>B），不是中性灰：纯黑只是把"纸变黑"，不换材质。
  /// 换成中性灰会和全站暖调的文字、封面、焦糖橙打架。
  static const black = _Paper(
    surface: Color(0xFF000000),
    lowest: Color(0xFF0A0908),
    low: Color(0xFF17140F),
    container: Color(0xFF1C1813),
    high: Color(0xFF231E18),
    highest: Color(0xFF2B251E),
    onSurface: Color(0xFFF1EAE0),
    onSurfaceVariant: Color(0xFFA99C8D),
    outline: Color(0xFF5E5248),
    outlineVariant: Color(0xFF3A322A),
  );
}

ColorScheme appColorScheme(
  Brightness brightness,
  Color seed, {
  bool pureBlack = false,
}) {
  // 1.9.99：按（亮度, 种子色）缓存。`ColorScheme.fromSeed` 的 expressive 变体
  // 要走一遍 HCT 色空间换算，单次 3~6ms。以前每次 buildTheme 都现算，
  // 而 buildTheme 挂在 MaterialApp 的 theme/darkTheme 上——字号滑块每跨一档
  // 就把亮暗两套色板各重算一次，拖起来是能感觉到的顿。
  //
  // 1.9.120：key 加一位 pureBlack——漏了它，开纯黑会直接命中暖褐纸的缓存。
  final key = (brightness, seed.hashCode, pureBlack);
  final hit = _schemeCache[key];
  if (hit != null) return hit;
  final base = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.expressive,
  );
  final light = brightness == Brightness.light;
  // 纯黑只在深色成立；浅色下"纯黑纸"没有对应物，按暖白纸走。
  final paper = light
      ? _Paper.warm
      : (pureBlack ? _Paper.black : _Paper.warmDark);
  // 强调色底：浅色下用墨棕，深色下反过来用米白，两种都只占很小面积。
  final ink = paper.onSurface;
  final onInk = light ? const Color(0xFFFDF4EA) : const Color(0xFF201811);
  // 「我选了它」那块实底（1.9.63）。
  //
  // 浅色下就是墨：近黑的块压在同一张纸上，深色字反过来写——和 1.9.61 一样。
  //
  // 深色下不能跟着 ink 走。ink 在深色是近白的米色（#F3EADF），拿它当底，
  // 底栏指示器、筛选胶囊、分段控件、列表选中行、分组签会一起变成白块——
  // 深色页面上最亮的东西恰好是"我选了什么"，一屏三五块白，比浅色下还吵，
  // 而且和真正的纸面（#14100C）拉开太大，像贴了几张便签。
  // 所以深色下另给一档暖灰：比纸面亮两档、比 surfaceContainerHighest 再亮一点，
  // 像一张压上去的卡纸；字仍然用 ink 的米白，读得清，也不抢。
  //
  // `primaryContainer` 也走这一对（1.9.63 一起收）：它在这套色板里从来不是
  // "另一支颜色"，而是同一个墨容器——左滑露出层、编辑页步骤序号、随机挑菜里的
  // 「荤」标都是它。深色巡检时那个「荤」标正是全屏最亮的一小块白，和「素」的
  // 深绿、「主食」的深灰并排时，一眼就看出这三个本来同级的标签分了等。
  // 纯黑下这一档要单独抬：`#453930` 在暖褐纸（#14100C）上合适，压在真黑上
  // 会显出一块偏亮的暖色斑，所以走 `#2A2320`，和 black 纸的 highest 同量级。
  final selectedContainer = light
      ? ink
      : (pureBlack ? const Color(0xFF2A2320) : const Color(0xFF453930));
  final onSelectedContainer = light ? onInk : ink;
  // 1.9.120（U17）：强调色交给种子。纸面 / 墨 / 线仍然写死，理由见上。
  final accent = appAccentColor(brightness, seed);
  final onAccent = appOnAccentColor(brightness, seed);
  final scheme = base.copyWith(
    surface: paper.surface,
    surfaceContainerLowest: paper.lowest,
    surfaceContainerLow: paper.low,
    surfaceContainer: paper.container,
    surfaceContainerHigh: paper.high,
    surfaceContainerHighest: paper.highest,
    onSurface: paper.onSurface,
    onSurfaceVariant: paper.onSurfaceVariant,
    outline: paper.outline,
    outlineVariant: paper.outlineVariant,
    primary: accent,
    onPrimary: onAccent,
    primaryContainer: selectedContainer,
    onPrimaryContainer: onSelectedContainer,
    // 次色 / 三色不跟种子：它们在这套色板里只当"暖棕的家属"用
    // （拖动手柄、评分星、极少量的次级标签），换一支色相就会和暖纸打架。
    secondary: light ? const Color(0xFF6F5B4B) : const Color(0xFFDCC6B3),
    onSecondary: light ? const Color(0xFFFFF8F2) : const Color(0xFF3A291C),
    secondaryContainer: selectedContainer,
    onSecondaryContainer: onSelectedContainer,
    tertiary: light ? const Color(0xFF6C7A57) : const Color(0xFFB9C7A3),
    onTertiary: light ? const Color(0xFFFFFFFF) : const Color(0xFF243016),
    surfaceTint: accent,
  );
  return _schemeCache[key] = scheme;
}

/// 色板缓存。ColorScheme 不可变，按 key 存住可以直接复用。
///
/// 1.9.120：key 从两位变三位（加 pureBlack）。纯黑纸和暖褐纸是两套完全不同的
/// 角色值，共用一个 key 会让"刚打开纯黑，看到的还是暖褐"。
final Map<(Brightness, int, bool), ColorScheme> _schemeCache = {};

/// Material 侧的主题。
///
/// 1.7.39 起里面的数值都取自 [design_tokens]，不再就地写 magic number；
/// 圆角从 16 收到 [AppRadius.card]，输入框换成 [AppRadius.control]。
ThemeData buildTheme(
  Brightness brightness, {
  Color seed = const Color(0xFFD2601A),
  bool pureBlack = false,
}) {
  // 1.9.99：ThemeData 构造 + 15 档字阶 toTextTheme() 也不便宜，同样缓存。
  final key = (brightness, seed.hashCode, pureBlack);
  final hit = _themeCache[key];
  if (hit != null) return hit;
  // Material 与 M3E 用同一张色板，避免两套树的角色色漂移
  // （同一页里混着 Material 底栏和 M3E 按钮时最明显）。
  final scheme = appColorScheme(brightness, seed, pureBlack: pureBlack);
  return _themeCache[key] = ThemeData(
    colorScheme: scheme,
    // 排版整条链交给 M3E 的 15 档：页面里 `textTheme.titleMedium` 这类写法
    // 拿到的大小/行高/字距/字重，和 M3E 组件自己画出来的完全同一套。
    textTheme: appTypeScale.apply(color: scheme.onSurface).toTextTheme(),
    // 1.8.92：页面底色交给 PaperTexture 画（暖纸 + 3% 纸纹），
    // 所以 Scaffold 自己不能再铺一层不透明色，否则纹理会整片被盖掉。
    scaffoldBackgroundColor: const Color(0x00000000),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: scheme.surfaceTint,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
    ),
    // 1.7.43：场上已经没有 Material 的输入框了（全走 AppTextField /
    // AppFormField），这层 inputDecorationTheme 一并去掉，免得以后又从哪里
    // 冒出一个下划线框被它兜住。
  );
}

/// Material 侧主题缓存（同 [_expressiveCache] 的理由）。
final Map<(Brightness, int, bool), ThemeData> _themeCache = {};

/// 卡片底色（1.8.7 起）：亮色比纸面更白一档，深色比纸面亮一档。
///
/// 卡片、`AppCard`、以及任何"要贴在卡片里假装没底"的裸行都得用同一档——
/// 1.8.99 清单行偷懒写死 `surfaceContainerLowest`，深色下比卡片暗两级，
/// 一眼就能看出七条深色横带（1.8.100 修）。要跟卡片同色就调这个，别手写。
Color cardSurface(ColorScheme scheme, Brightness brightness) =>
    brightness == Brightness.light
    ? scheme.surfaceContainerLowest
    : scheme.surfaceContainerLow;

/// 「识别没把握」的提示色（1.9.100）。
///
/// 以前在编辑页硬编码 `#E69138` 一处、`0x1FE69138` 一处。深色底
/// （`#14100C`）上这个橙的对比度只有约 3.4:1，低于正文 4.5:1 的门槛——
/// 恰恰是「需要被看见」的提示，在深色下最看不清。深色换一档更亮的橙
/// （约 8:1），浅色保持原样不动。
Color warnAccent(Brightness brightness) => brightness == Brightness.dark
    ? const Color(0xFFFFB86B)
    : const Color(0xFFE69138);

/// [warnAccent] 的淡底版本：编辑页「这行认错了」的输入框底色。
Color warnTint(Brightness brightness) => brightness == Brightness.dark
    ? const Color(0x24FFB86B)
    : const Color(0x1FE69138);

/// Material 3 Expressive 侧的主题（1.7.39 起全量换的新观感）。
///
/// 用的是 expressive 的配色变体——同一颗种子色会生成更饱和的一套角色色，
/// 所以六套种子色在观感上会比 1.7.38 更"有精神"，深浅两态都要重新核对对比度。
///
/// 中文字形交给系统黑体（不内置思源）：M3 ETypography 默认的西文字体
/// 在中文上会自动回落到系统字体，观感更接近原生，也不占包体积。
M3EThemeData buildExpressiveTheme(
  Brightness brightness, {
  Color seed = const Color(0xFFD2601A),
  bool pureBlack = false,
}) {
  final key = (brightness, seed.hashCode, pureBlack);
  final cached = _expressiveCache[key];
  if (cached != null) return cached;

  final base = appColorScheme(brightness, seed, pureBlack: pureBlack);
  final data = M3EThemeData(
    colorScheme: M3EColorScheme.fromColorScheme(base),
    typography: M3ETypography.material3(),
    // 1.8.7：列表项不要自带那层「分段式容器」。M3E 默认给每行套一个 16dp 外圆
    // 的底色块，行挨着行的时候，左右两边缘的圆角会在视觉上留下两根竖着的短线
    // （统计页「最常做」那一组最容易看见，像没画完的框）。行本身保持透明、
    // 让外面那张卡片当底，是更干净的一套。
    listTheme: const M3EListTheme(
      item: M3EListItemTheme(style: M3EListStyle.standard),
    ),
    // 1.9.125（U03 收尾）：胶囊左右内边距 16 → 12。
    //
    // 识别规则页那五枚（全部/主料/辅料/调料/自定义）在 135% 下内容 369dp，
    // 加左右各 20 的边距是 409 对屏宽 411——右端那 20dp 边距一点不剩，
    // 最后一枚的右缘贴死在屏幕上，再盖 56 宽的渐隐带，读起来就是"被切了"。
    //
    // 只收间距（8→4 省 16）或只改文案（「自定义」→「自定」省 19）都不够，
    // 收内边距是唯一对**每一枚**都生效的杠杆：五枚一起省 40dp，内容落到 329，
    // 20 的边距回来了。12 在 4pt 基准内（4/8/12/16/20），不破 §1。
    //
    // 作用面是全站六个调用点：首页标签行、选菜页份量行、编辑页三处、识别规则页。
    // 每枚窄 8dp、高度仍是 32；首页那排因此能多露近一枚。
    chipTheme: M3EChipTheme.defaults.copyWith(
      labelStartPadding: 12,
      endPadding: 12,
    ),
    // 1.9.132（纯黑巡检）：纯黑纸下开关的两档轨道默认几乎同色——
    // 开 = primaryContainer #2A2320、关 = surfaceContainerHighest #2B251E，
    // 压在卡片 #17140F 上只能靠白色滑块认开没开。给纯黑单独抬一档：
    // 开 #6B5745（对卡片约 2.8:1，明显是"亮着的暖褐轨"），关 #322B23
    // （比卡片亮一点、比开态暗一半，开/关一眼分得开）；暖褐纸与浅色不动。
    switchTheme: brightness == Brightness.dark && pureBlack
        ? const M3ESwitchTheme(
            selectedTrackColor: Color(0xFF6B5745),
            unselectedTrackColor: Color(0xFF322B23),
          )
        : M3ESwitchTheme.defaults,
    // 卡片的三级高度（1.9 P1）：静止平铺，悬停抬一档，按下抬到 L2。
    // M3E 默认按下是 level0——按下去只有一层淡淡的状态色，厚度没有变化，
    // 摸起来"像贴纸"。给按下补一点真实高度，是这一版手感的主要来源；
    // 抬起/落回都由卡片自己的 animationDuration 走，不用额外写动画。
    cardTheme: M3ECardTheme(
      // 1.8.7：卡片默认色从「surfaceContainerHighest 一大块米色」改成
      // 「比纸面更白的一张纸」（深色下反过来比底色亮一档），边界交给调用点
      // 那一根发丝线。见 AppCard 的默认描边。
      filledContainerColor: cardSurface(base, brightness),
      elevatedContainerColor: cardSurface(base, brightness),
      filledElevation: M3EElevation.level0,
      filledHoverElevation: M3EElevation.level1,
      filledPressedElevation: M3EElevation.level2,
      outlinedElevation: M3EElevation.level0,
      outlinedHoverElevation: M3EElevation.level1,
      outlinedPressedElevation: M3EElevation.level2,
    ),
  );
  _expressiveCache[key] = data;
  return data;
}

/// 按（亮度, 种子色）缓存：主题对象在 widget 树里被反复读取，
/// 每次 build 重算 scheme 会白掉帧。
final Map<(Brightness, int, bool), M3EThemeData> _expressiveCache = {};
