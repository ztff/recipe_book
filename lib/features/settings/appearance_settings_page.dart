import 'package:material_ui/material_ui.dart';

import '../../core/app_settings.dart';
import '../../core/theme.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_fields.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import '../../widgets/app_bars.dart';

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
                  child: Text('主题模式', style: TextStyle(color: scheme.onSurfaceVariant)),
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
                    onSelectionChanged: (v) => _apply(s.copyWith(themeMode: v.first)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: Text('主题色', style: TextStyle(color: scheme.onSurfaceVariant)),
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
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => _apply(s.copyWith(seedIndex: i)),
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
                                  ? const Icon(Icons.check, size: 18, color: Colors.white)
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const M3EDivider(),
                AppListTile(
                  leading: const Icon(Icons.format_size),
                  title: Text('字号  ' + (s.textScale * 100).round().toString() + '%'),
                ),
                // M3E 的列表项只收一行说明文字，滑块放不进 subtitle，
                // 所以拿出来单独占一行，铺满整个卡片宽度。
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: M3ESlider(
                    value: s.textScale,
                    min: 0.85,
                    max: 1.35,
                    divisions: 10,
                    label: (s.textScale * 100).round().toString() + '%',
                    onChanged: (v) => _apply(s.copyWith(textScale: v)),
                  ),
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
              subtitle: Text(kSortOptions
                  .firstWhere((o) => o.$1 == s.defaultSort,
                      orElse: () => kSortOptions.first)
                  .$2),
              trailing: DropdownButton<String>(
                value: s.defaultSort,
                underline: const SizedBox.shrink(),
                items: [
                  for (final o in kSortOptions)
                    DropdownMenuItem(value: o.$1, child: Text(o.$2)),
                ],
                onChanged: (v) {
                  if (v != null) _apply(s.copyWith(defaultSort: v));
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
