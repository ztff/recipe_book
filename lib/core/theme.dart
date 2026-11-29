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

/// Material 侧的主题。
///
/// 1.7.39 起里面的数值都取自 [design_tokens]，不再就地写 magic number；
/// 圆角从 16 收到 [AppRadius.card]，输入框换成 [AppRadius.control]。
ThemeData buildTheme(
  Brightness brightness, {
  Color seed = const Color(0xFFD2601A),
}) {
  // Material 与 M3E 用同一个 expressive 配色变体，避免两套树的角色色漂移
  // （同一页里混着 Material 底栏和 M3E 按钮时最明显）。
  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.expressive,
  );
  return ThemeData(
    colorScheme: scheme,
    // 排版整条链交给 M3E 的 15 档：页面里 `textTheme.titleMedium` 这类写法
    // 拿到的大小/行高/字距/字重，和 M3E 组件自己画出来的完全同一套。
    textTheme: appTypeScale.apply(color: scheme.onSurface).toTextTheme(),
    scaffoldBackgroundColor: scheme.surface,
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

  final base = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.expressive,
  );
  final data = M3EThemeData(
    colorScheme: M3EColorScheme.fromColorScheme(base),
    typography: M3ETypography.material3(),
    // 卡片的三级高度（1.9 P1）：静止平铺，悬停抬一档，按下抬到 L2。
    // M3E 默认按下是 level0——按下去只有一层淡淡的状态色，厚度没有变化，
    // 摸起来"像贴纸"。给按下补一点真实高度，是这一版手感的主要来源；
    // 抬起/落回都由卡片自己的 animationDuration 走，不用额外写动画。
    cardTheme: const M3ECardTheme(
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
