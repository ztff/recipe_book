import '../../platform/material_bridge.dart';

import '../../core/app_settings.dart';
import '../../core/theme.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_fields.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgets/app_bars.dart';
import '../../widgets/app_selects.dart';

/// 外观与列表：主题模式、主题色、字号、列表默认排序。
class AppearanceSettingsPage extends StatefulWidget {
  const AppearanceSettingsPage({super.key});

  @override
  State<AppearanceSettingsPage> createState() => _AppearanceSettingsPageState();
}

class _AppearanceSettingsPageState extends State<AppearanceSettingsPage> {
  void _apply(AppSettings next) {
    updateSettings(next);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = appSettings.value;
    return Scaffold(
      appBar: appTopBar(context, title: '外观与列表'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: Text(
                    '主题模式',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: AppSegmentedButton<AppThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      M3ESegment(value: AppThemeMode.system, label: '跟随系统'),
                      M3ESegment(value: AppThemeMode.light, label: '浅色'),
                      M3ESegment(value: AppThemeMode.dark, label: '深色'),
                    ],
                    selected: {s.themeMode},
                    onSelectionChanged: (v) =>
                        _apply(s.copyWith(themeMode: v.first)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: Text(
                    '主题色',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < kSeedColors.length; i++)
                        M3ETooltip(
                          message: kSeedColors[i].$2,
                          child: AppTappable(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => _apply(s.copyWith(seedIndex: i)),
                            semanticLabel: kSeedColors[i].$2,
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: kSeedColors[i].$1,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  width: s.seedIndex == i ? 3 : 0,
                                  color: scheme.onSurface,
                                ),
                              ),
                              child: s.seedIndex == i
                                  ? const Icon(
                                      Icons.check,
                                      size: 18,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const M3EDivider(),
                // 1.9.77：这行以前是手拼的图标 + 文字。1.7.42 时 M3E 的列表项
                // 静止也铺一层自己的面色，套在卡片里就是一块异色面板，只好手拼。
                // 1.8.7 在 theme 里把列表项统一设成 M3EListStyle.standard（静止
                // 不画、按下才画），手拼的理由早就不在了，这版换回列表项，
                // 文字排版和卡片里其它行一致（16 / 14）。
                AppListTile(
                  leading: Icon(
                    Icons.format_size,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: const Text('字号'),
                  // 当前值放行尾而不是拼进标题里（原来「字号  135%」一个标题
                  // 塞两样东西，数字也不跟滑块对齐）。放到最右边正好压在滑块
                  // 满格的那一端，读起来是「这根滑块现在是 135%」。
                  trailing: Text(
                    (s.textScale * 100).round().toString() + '%',
                    // 行尾的值跟「默认排序」那行的「最近更新」同一档（14 / 灰），
                    // 不要因为行标题是 16 就把值也放大。
                    style: appRowSubtitle(context),
                  ),
                ),
                // 滑块放不进列表项的副标题，单独占一行，铺满整个卡片宽度。
                //
                // 滑块本身不跟着字号放大：全局 textScaler 一变，M3E 滑块的
                // 坐标换算会失准 —— 调到 135% 之后就拖不回来了（1.7.42 实测
                // 复现）。它是个控件不是文字，本来也不该跟着放大。
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: MediaQuery.withNoTextScaling(
                    child: M3ESlider(
                      value: s.textScale,
                      min: 0.85,
                      max: 1.35,
                      divisions: 10,
                      label: (s.textScale * 100).round().toString() + '%',
                      onChanged: (v) => _apply(s.copyWith(textScale: v)),
                    ),
                  ),
                ),
                const M3EDivider(),
                // 1.9.77：也换回列表项了（同上）。开关仍然只由开关自己响应，
                // 整行不接管点击——跟烹饪模式那页一致。
                AppSwitchTile(
                  leading: Icon(Icons.blur_on, color: scheme.onSurfaceVariant),
                  title: const Text('减少视觉效果'),
                  subtitle: const Text('老机器可关掉毛玻璃'),
                  value: s.reduceEffects,
                  onChanged: (v) => _apply(s.copyWith(reduceEffects: v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('菜谱列表', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          AppCard(
            color: scheme.surfaceContainerLow,
            child: AppListTile(
              leading: const Icon(Icons.sort),
              title: const Text('默认排序'),
              // 1.9.73：这里原来把当前值（「最近更新」）又写了一遍副标题，
              // 一眼看过去同一行出现两次同一个词。值已经在右侧的
              // AppSelectInline 里，副标题只保留"这条管什么"的信息——
              // 而它管的正是这张卡所在的「菜谱列表」，没有再要说的。
              trailing: AppSelectInline<String>(
                value: s.defaultSort,
                items: kSortOptions,
                onChanged: (v) => _apply(s.copyWith(defaultSort: v)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
