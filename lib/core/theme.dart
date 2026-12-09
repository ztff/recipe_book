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

/// 手工校准的角色色（1.8.7「质感」轮）。
///
/// 起因：`fromSeed` + expressive 变体会把一颗橙色种子摊成好几套互不相干的
/// 色相——FAB 是淡紫（primaryContainer）、选中的胶囊是浅绿
/// （secondaryContainer）、主色是橙，一屏三种颜色各说各话，看着像素材拼的。
///
/// 这里只覆盖真正决定观感的那十几个角色，收敛成「暖白纸面 + 墨色字 +
/// 一点焦糖橙」：纸面留一点点暖，卡片比纸面更白，强调实底（FAB、选中的
/// 胶囊、做过几次那个小标）一律走墨色，全屏饱和色只剩下主操作那一处。
///
/// 种子色仍然参与（六个主题色仍然能换），只是不再由它决定整张色板——
/// 换了种子之后是"暖色的深度不同"，而不是"整个 App 换个色系"。
ColorScheme appColorScheme(Brightness brightness, Color seed) {
  // 1.9.99：按（亮度, 种子色）缓存。`ColorScheme.fromSeed` 的 expressive 变体
  // 要走一遍 HCT 色空间换算，单次 3~6ms。以前每次 buildTheme 都现算，
  // 而 buildTheme 挂在 MaterialApp 的 theme/darkTheme 上——字号滑块每跨一档
  // 就把亮暗两套色板各重算一次，拖起来是能感觉到的顿。
  final key = (brightness, seed.hashCode);
  final hit = _schemeCache[key];
  if (hit != null) return hit;
  final base = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.expressive,
  );
  final light = brightness == Brightness.light;
  // 强调色底：浅色下用墨棕，深色下反过来用米白，两种都只占很小面积。
  final ink = light ? const Color(0xFF241A13) : const Color(0xFFF3EADF);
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
  final selectedContainer = light ? ink : const Color(0xFF453930);
  final onSelectedContainer = light ? onInk : ink;
  final scheme = base.copyWith(
    surface: light ? const Color(0xFFFFFCF8) : const Color(0xFF14100C),
    surfaceContainerLowest: light
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF0E0B08),
    surfaceContainerLow: light
        ? const Color(0xFFFBF6F0)
        : const Color(0xFF1B1612),
    surfaceContainer: light
        ? const Color(0xFFF7F1E9)
        : const Color(0xFF201A15),
    surfaceContainerHigh: light
        ? const Color(0xFFF2EAE1)
        : const Color(0xFF282119),
    surfaceContainerHighest: light
        ? const Color(0xFFECE2D7)
        : const Color(0xFF302820),
    onSurface: ink,
    onSurfaceVariant: light
        ? const Color(0xFF7A6A5C)
        : const Color(0xFFAC9B8B),
    outline: light ? const Color(0xFFB3A093) : const Color(0xFF6F5F51),
    outlineVariant: light
        ? const Color(0xFFE5D8CA)
        : const Color(0xFF3B322A),
    primary: light ? const Color(0xFFB0561F) : const Color(0xFFF0A46A),
    onPrimary: light ? const Color(0xFFFFF8F2) : const Color(0xFF3A1B08),
    primaryContainer: selectedContainer,
    onPrimaryContainer: onSelectedContainer,
    secondary: light ? const Color(0xFF6F5B4B) : const Color(0xFFDCC6B3),
    onSecondary: light ? const Color(0xFFFFF8F2) : const Color(0xFF3A291C),
    secondaryContainer: selectedContainer,
    onSecondaryContainer: onSelectedContainer,
    tertiary: light ? const Color(0xFF6C7A57) : const Color(0xFFB9C7A3),
    onTertiary: light ? const Color(0xFFFFFFFF) : const Color(0xFF243016),
    surfaceTint: light ? const Color(0xFFB0561F) : const Color(0xFFF0A46A),
  );
  return _schemeCache[key] = scheme;
}

/// 色板缓存。ColorScheme 不可变，按 key 存住可以直接复用。
final Map<(Brightness, int), ColorScheme> _schemeCache = {};

/// Material 侧的主题。
///
/// 1.7.39 起里面的数值都取自 [design_tokens]，不再就地写 magic number；
/// 圆角从 16 收到 [AppRadius.card]，输入框换成 [AppRadius.control]。
ThemeData buildTheme(
  Brightness brightness, {
  Color seed = const Color(0xFFD2601A),
}) {
  // 1.9.99：ThemeData 构造 + 15 档字阶 toTextTheme() 也不便宜，同样缓存。
  final key = (brightness, seed.hashCode);
  final hit = _themeCache[key];
  if (hit != null) return hit;
  // Material 与 M3E 用同一张色板，避免两套树的角色色漂移
  // （同一页里混着 Material 底栏和 M3E 按钮时最明显）。
  final scheme = appColorScheme(brightness, seed);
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
final Map<(Brightness, int), ThemeData> _themeCache = {};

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
}) {
  final key = (brightness, seed.hashCode);
  final cached = _expressiveCache[key];
  if (cached != null) return cached;

  final base = appColorScheme(brightness, seed);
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
final Map<(Brightness, int), M3EThemeData> _expressiveCache = {};
