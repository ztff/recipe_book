import '../platform/material_bridge.dart';

import '../data/db.dart';
import '../data/db_holder.dart';
import 'lan_share.dart';
import 'nav_pages.dart';
import 'theme.dart';

enum AppThemeMode { system, light, dark }

/// 列表排序方式，索引与列表页下拉菜单一致。
const kSortOptions = <(String, String)>[
  ('recent', '最近更新'),
  ('cook', '做得多'),
  ('fast', '用时短'),
  ('rating', '评分高'),
  ('name', '按名称'),
];

@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.system,
    this.seedIndex = 0,
    this.textScale = 1.0,
    this.keepAwake = true,
    this.timerSound = true,
    this.timerVibrate = true,
    this.timerNotify = true,
    this.defaultSort = 'recent',
    this.lanReceive = false,
    this.navOrder = kDefaultNavOrder,
    this.reduceEffects = false,
    this.pureBlack = false,
    this.frostedGlass = false,
    this.dynamicColor = false,
  });

  final AppThemeMode themeMode;
  final int seedIndex;
  final double textScale;
  final bool keepAwake;
  final bool timerSound;
  final bool timerVibrate;

  /// 切到后台/锁屏时，到点是否弹系统通知。
  final bool timerNotify;

  final String defaultSort;

  /// 是否允许同一 Wi-Fi 下的其他设备把菜谱发到本机。
  ///
  /// 1.9.59 起默认关。开着就意味着**启动即绑端口**：既监听任意地址的 HTTP，
  /// 又占着 45455 听广播，Windows 会为这个端口弹一次防火墙授权框——
  /// 而绝大多数时候没人要发菜谱过来。要用的时候在设置里打开，弹窗也就
  /// 落在「你刚点了要接收」之后，不再出现在第一次启动。
  final bool lanReceive;

  /// 底部导航四个页面的摆放顺序，在设置里调。
  final List<NavPage> navOrder;

  /// 减少视觉效果：关掉毛玻璃这类每帧都要重绘的效果。
  ///
  /// 不是「动画开关」，动画那边走系统无障碍设置（见 `AppMotion.enabled`）。
  /// 这个是给低端机留的出口：毛玻璃在老机器上会明显掉帧，关掉就退回纯色。
  final bool reduceEffects;

  /// 背景纯黑（1.9.120 · U19a）：深色下纸面从暖褐 `#14100C` 换成真黑 `#000000`。
  ///
  /// 只在**深色**生效——浅色下"纯黑"没有对应物，选了也按暖白纸渲染
  /// （外观页那一行的副标题会写明这一点，不做静默忽略）。
  /// 纯黑下纸纹不画：黑底上 4% 的暖白纤维会读成一层灰噪点，把"黑"弄脏。
  final bool pureBlack;

  /// 半透毛玻璃（1.9.120 · U19d）：底栏背后做高斯模糊 + 70% 半透明底色。
  ///
  /// 与 [reduceEffects] 是降级关系：`reduceEffects` 打开时这一项失效、退回纯色
  /// （老机器上 BackdropFilter 每帧重绘，掉帧明显）。外观页那一行也据实显示。
  final bool frostedGlass;

  /// 底栏这一刻到底要不要磨砂：自身开关 + 没被"减少视觉效果"降级。
  ///
  /// 调用点只读这个，别在页面里自己拼 `frostedGlass && !reduceEffects`——
  /// 漏一处就会出现"外观页说关了、底栏还在糊"。
  bool get frostedGlassActive => frostedGlass && !reduceEffects;

  /// 跟随壁纸取色（1.9.124 · U19b）：种子换成系统给的 primary。
  ///
  /// 只在 Android 12+ 有值；拿不到时 [seedFor] 回退到 [seedColor]，所以库里
  /// 存着 true 也不会把界面变成"没有种子的主题"。
  ///
  /// 与六色点是**互斥**关系：这一项开着，外观页六个色点置灰、点不动。
  /// 不互斥就会出现"点了色点、界面不动"——U17 踩过的正是这个坑。
  final bool dynamicColor;

  /// 这一刻用哪支种子：动态取色开着、且系统真的给得出，才用系统色。
  ///
  /// [system] 由 `DynamicColorBuilder` 交上来（取 `light.primary`）；传 null
  /// 表示这台设备给不出（Android 12 以下、桌面端），退回手选那一支。
  ///
  /// 为什么取 light 那一支：Monet 给的浅深两套 primary **色相相同**，只差明度，
  /// 而真正的明度在 `appAccentColor()` 里还要按相对亮度重解一次，所以带哪个进去
  /// 结果都一样，取哪个省事取哪个。
  Color seedFor(Color? system) =>
      dynamicColor && system != null ? system : seedColor;

  /// 这一刻纸面要不要走纯黑：只在当前是深色时成立。
  ///
  /// 浅色 + 纯黑 = 暖白纸；传进来的是**实际生效的亮度**（`Theme.of(context).brightness`），
  /// 不是 `themeMode`——跟随系统时后者永远是 system，判不出当前是哪一态。
  bool pureBlackFor(Brightness brightness) =>
      pureBlack && brightness == Brightness.dark;

  Color get seedColor {
    final i = seedIndex.clamp(0, kSeedColors.length - 1);
    return kSeedColors[i].$1;
  }

  ThemeMode get flutterMode => switch (themeMode) {
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.system => ThemeMode.system,
  };

  AppSettings copyWith({
    AppThemeMode? themeMode,
    int? seedIndex,
    double? textScale,
    bool? keepAwake,
    bool? timerSound,
    bool? timerVibrate,
    bool? timerNotify,
    String? defaultSort,
    bool? lanReceive,
    List<NavPage>? navOrder,
    bool? reduceEffects,
    bool? pureBlack,
    bool? frostedGlass,
    bool? dynamicColor,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      seedIndex: seedIndex ?? this.seedIndex,
      textScale: textScale ?? this.textScale,
      keepAwake: keepAwake ?? this.keepAwake,
      timerSound: timerSound ?? this.timerSound,
      timerVibrate: timerVibrate ?? this.timerVibrate,
      timerNotify: timerNotify ?? this.timerNotify,
      defaultSort: defaultSort ?? this.defaultSort,
      lanReceive: lanReceive ?? this.lanReceive,
      navOrder: navOrder ?? this.navOrder,
      reduceEffects: reduceEffects ?? this.reduceEffects,
      pureBlack: pureBlack ?? this.pureBlack,
      frostedGlass: frostedGlass ?? this.frostedGlass,
      dynamicColor: dynamicColor ?? this.dynamicColor,
    );
  }

  static AppSettings load(AppDb db) {
    String? g(String k) {
      try {
        return db.getSetting(k);
      } catch (_) {
        return null;
      }
    }

    return AppSettings(
      themeMode: AppThemeMode.values.firstWhere(
        (e) => e.name == (g('theme_mode') ?? 'system'),
        orElse: () => AppThemeMode.system,
      ),
      seedIndex: int.tryParse(g('seed_index') ?? '0') ?? 0,
      // 库里的值可能来自旧版本或被改坏：跟滑块范围对齐，别让 0 或 10 把整站排版搞崩
      textScale: (double.tryParse(g('text_scale') ?? '1') ?? 1.0).clamp(
        0.85,
        1.35,
      ),
      keepAwake: (g('keep_awake') ?? '1') == '1',
      timerSound: (g('timer_sound') ?? '1') == '1',
      timerVibrate: (g('timer_vibrate') ?? '1') == '1',
      timerNotify: (g('timer_notify') ?? '1') == '1',
      defaultSort: g('default_sort') ?? 'recent',
      // 1.9.59：默认不监听。以前默认开，等于一装好就往局域网广播、占端口，
      // Windows 首次启动会弹「防火墙已阻止此应用」——一个菜谱 App 开口要网络
      // 权限，看着就不对。现在默认关，用户在设置里主动打开才绑端口。
      lanReceive: (g('lan_receive') ?? '0') == '1',
      navOrder: parseNavOrder(g('nav_order')),
      // 默认关闭：新机器不需要为了省电牺牲效果，老机器用户自己关
      reduceEffects: (g('reduce_effects') ?? '0') == '1',
      // 两项都默认关：纯黑和毛玻璃都会改掉整站观感，是"要了才给"的效果，
      // 不该让第一次打开的人先看到一版奇怪的界面。
      pureBlack: (g('pure_black') ?? '0') == '1',
      frostedGlass: (g('frosted_glass') ?? '0') == '1',
      // 也默认关：跟着壁纸走是"换一种配色来源"，不是更好的默认。
      dynamicColor: (g('dynamic_color') ?? '0') == '1',
    );
  }

  void persist(AppDb db) {
    // 一次事务提交完：中途被打断时不会出现「主题存了、字号没存」
    db.runInTransaction(() {
      db.setSetting('theme_mode', themeMode.name);
      db.setSetting('seed_index', seedIndex.toString());
      db.setSetting('text_scale', textScale.toStringAsFixed(2));
      db.setSetting('keep_awake', keepAwake ? '1' : '0');
      db.setSetting('timer_sound', timerSound ? '1' : '0');
      db.setSetting('timer_vibrate', timerVibrate ? '1' : '0');
      db.setSetting('timer_notify', timerNotify ? '1' : '0');
      db.setSetting('default_sort', defaultSort);
      db.setSetting('lan_receive', lanReceive ? '1' : '0');
      db.setSetting('nav_order', encodeNavOrder(navOrder));
      db.setSetting('reduce_effects', reduceEffects ? '1' : '0');
      db.setSetting('pure_black', pureBlack ? '1' : '0');
      db.setSetting('frosted_glass', frostedGlass ? '1' : '0');
      db.setSetting('dynamic_color', dynamicColor ? '1' : '0');
    });
  }
}

/// 全局设置：改一次，整个应用跟着重建。
final ValueNotifier<AppSettings> appSettings = ValueNotifier<AppSettings>(
  const AppSettings(),
);

/// App 内字号滑块和系统字号合成之后的实际倍数（1.9.99）。
///
/// 以前是**替换**：`TextScaler.linear(appScale)` 把系统字号整个丢掉，Android
/// 把字体调到 150% 的用户进这个 App 看到的还是 100%，无障碍设置形同虚设。
///
/// 现在取两者较大的那个：
/// - App 100% + 系统 150% → 150%（尊重系统设置，这是原始动机）；
/// - App 135% + 系统 100% → 135%（滑块照旧）；
/// - 两者都大也不会相乘成 200%。
///
/// 上限仍然是 1.35 —— 全量「窄屏 + 大字」巡检只做过这个档位，再往上没验证过，
/// 不能让用户自己滚进一片溢出。
double effectiveTextScale(double appScale, double systemScale) {
  final sys = (systemScale.isFinite && systemScale > 0) ? systemScale : 1.0;
  final app = (appScale.isFinite && appScale > 0) ? appScale : 1.0;
  return (app > sys ? app : sys).clamp(0.85, 1.35).toDouble();
}

void loadSettings() {
  appSettings.value = AppSettings.load(appDb);
}

void updateSettings(AppSettings next) {
  appSettings.value = next;
  try {
    next.persist(appDb);
  } catch (_) {}
  // 接收开关一改就立即生效，不用重启
  LanReceiver.instance.sync(next.lanReceive);
}
