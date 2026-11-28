import 'package:material_ui/material_ui.dart';

import '../data/db.dart';
import '../main.dart';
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
      textScale: double.tryParse(g('text_scale') ?? '1') ?? 1.0,
      keepAwake: (g('keep_awake') ?? '1') == '1',
      timerSound: (g('timer_sound') ?? '1') == '1',
      timerVibrate: (g('timer_vibrate') ?? '1') == '1',
      timerNotify: (g('timer_notify') ?? '1') == '1',
      defaultSort: g('default_sort') ?? 'recent',
    );
  }

  void persist(AppDb db) {
    db.setSetting('theme_mode', themeMode.name);
    db.setSetting('seed_index', seedIndex.toString());
    db.setSetting('text_scale', textScale.toStringAsFixed(2));
    db.setSetting('keep_awake', keepAwake ? '1' : '0');
    db.setSetting('timer_sound', timerSound ? '1' : '0');
    db.setSetting('timer_vibrate', timerVibrate ? '1' : '0');
    db.setSetting('timer_notify', timerNotify ? '1' : '0');
    db.setSetting('default_sort', defaultSort);
  }
}

/// 全局设置：改一次，整个应用跟着重建。
final ValueNotifier<AppSettings> appSettings =
    ValueNotifier<AppSettings>(const AppSettings());

void loadSettings() {
  appSettings.value = AppSettings.load(appDb);
}

void updateSettings(AppSettings next) {
  appSettings.value = next;
  try {
    next.persist(appDb);
  } catch (_) {}
}
