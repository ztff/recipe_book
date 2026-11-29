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
                // 字号这一行不用 AppListTile：列表项自带一层底色，套在卡片里
                // 会露出一块颜色不一样的面板（1.7.42 实测），这里直接用
                // 图标 + 文字，跟上面的「主题色」标题一个套路。
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: Row(
                    children: [
                      Icon(Icons.format_size, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 16),
                      Text(
                        '字号  ' + (s.textScale * 100).round().toString() + '%',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
                // M3E 的列表项只收一行说明文字，滑块放不进 subtitle，
                // 所以拿出来单独占一行，铺满整个卡片宽度。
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
                // 低端机的出口：毛玻璃每帧都要重绘一遍背后内容，老机器会掉帧。
                // 关掉之后所有 AppGlass 退化成 97% 不透明的纯色，位置和尺寸不变。
                //
                // 这行没走 AppSwitchTile：列表项自带一层不透明底色，套在卡片里
                // 会露出一块颜色不一样的面板（跟 1.7.42 字号那行同一个坑），
                // 所以照上面字号行的写法自己拼一行。
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Row(
                    children: [
                      Icon(Icons.blur_on, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '减少视觉效果',
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '关掉毛玻璃类效果，低端机更顺滑',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      MediaQuery.withNoTextScaling(
                        child: M3ESwitch(
                          value: s.reduceEffects,
                          onChanged: (v) =>
                              _apply(s.copyWith(reduceEffects: v)),
                        ),
                      ),
                    ],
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
              subtitle: Text(
                kSortOptions
                    .firstWhere(
                      (o) => o.$1 == s.defaultSort,
                      orElse: () => kSortOptions.first,
                    )
                    .$2,
              ),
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
