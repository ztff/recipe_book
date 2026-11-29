import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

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
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      isDense: true,
    ),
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
  );
  _expressiveCache[key] = data;
  return data;
}

/// 按（亮度, 种子色）缓存：主题对象在 widget 树里被反复读取，
/// 每次 build 重算 scheme 会白掉帧。
final Map<(Brightness, int), M3EThemeData> _expressiveCache = {};
