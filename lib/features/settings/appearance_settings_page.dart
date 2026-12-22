import '../../platform/material_bridge.dart';

import '../../core/app_settings.dart';
import '../../core/design_tokens.dart';
import '../../core/theme.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_fields.dart';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgets/app_bars.dart';


/// 外观：主题模式、主题色、字号、毛玻璃 / 纯黑 / 悬浮底栏等。
///
/// 1.9.132：原来的「列表默认排序」段已删（和首页右上角排序重复）。
class AppearanceSettingsPage extends StatefulWidget {
  const AppearanceSettingsPage({super.key});

  @override
  State<AppearanceSettingsPage> createState() => _AppearanceSettingsPageState();
}

class _AppearanceSettingsPageState extends State<AppearanceSettingsPage> {
  /// 这台设备到底给不给系统色（Android 12+ 才有）。null = 还没问出来。
  ///
  /// 问一次就够：它取决于系统版本，不看壁纸内容（壁纸换了色变，但"有没有"
  /// 不变）。拿不到就永久禁用那个开关，副标题据实说原因。
  bool? _systemColorAvailable;

  @override
  void initState() {
    super.initState();
    _probeSystemColor();
  }

  Future<void> _probeSystemColor() async {
    bool ok = false;
    try {
      // 用 getCorePalette 而不是 getAccentColor：dynamic_color 2.1.0 的 Android
      // 端 onMethodCall 只实现了 getCorePalette，getAccentColor 落到
      // `result.notImplemented()`（源码 android/.../DynamicColorPlugin.kt）。
      // 拿 getAccentColor 探，Android 16 上也会被判成"给不出系统色"——实测踩到，
      // 副标题直接写成「这台设备给不出系统色」，而 DynamicColorBuilder 那边
      // 走的是同一条 getCorePalette，其实一直是有色的。
      ok = await DynamicColorPlugin.getCorePalette() != null;
    } catch (_) {
      // 桌面端没有这条通道，抛 MissingPluginException 是正常情况，不是错误。
      ok = false;
    }
    if (!mounted) return;
    setState(() => _systemColorAvailable = ok);
  }

  /// 「跟随壁纸取色」那行的副标题：三种情况各说各的，别让人拨了发现没反应。
  String _dynamicSubtitle(AppSettings s) {
    if (_systemColorAvailable == null) return '正在读取系统配色…';
    if (_systemColorAvailable == false) {
      return '这台设备给不出系统色（Android 12 起才有）';
    }
    return s.dynamicColor ? '正跟着壁纸走，六个色点暂停' : '和手机壁纸用同一支色';
  }

  void _apply(AppSettings next) {
    updateSettings(next);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = appSettings.value;
    // 1.9.119：行尾这个百分比以前直接读 s.textScale（滑块的值）。可实际渲染
    // 用的是「App 设定」和「系统字号」里较大的那个（1.9.99 的 effectiveTextScale）。
    // 系统 135%、App 设 100% 时，这一行写着 100%、整页却按 135% 排——看起来
    // 像滑块坏了（本轮巡检踩的就是这个：截图全是 135%，页面上写着 100%）。
    // 现在行尾写**生效值**；两者不一致时再补一句，说明是系统那档在起作用。
    final effective = MediaQuery.textScalerOf(context).scale(1);
    final systemScale = MediaQueryData.fromView(View.of(context)).textScaler
        .scale(1);
    return Scaffold(
      appBar: appTopBar(context, title: '外观'),
      body: ListView(
        // 1.9.127 A3 批二：16 → AppSpace.page，设置主页与子页从此同一条左缘。
        padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 32),
        children: [
          AppCard(
            color: scheme.surfaceContainerLow,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1.9.127（A4 乙）：这张大卡里七段原本各写各的上下 padding，
                // 实际段间距是 10 / 6 / 12 / 4 / 10 / 4 —— 六种，没有一条注释。
                // 判据见 `AppSpace.cardY` 的注释：相邻两行说的是同一件事就用
                // `pair` 6，换一件事就用 `md` 12。这里是卡顶 → 标签 → 6 → 分段控件。
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.card,
                    AppSpace.cardY,
                    AppSpace.card,
                    AppSpace.pair,
                  ),
                  child: Text(
                    '主题模式',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                // 左右 12 是**分段控件自己的外壳**，不是卡片内边：它有选中块的
                // 圆角留白，按 16 收会看着比上面那行标签还靠里（原来就是 12 对 16）。
                //
                // 上下：顶 0 接着上一行标签底下的 6 ——「主题模式」和它的三选一
                // 是同一件事，间距只该有一份；底 12 是换段，下一段是「主题色」。
                // 原来写的是 8 / 4，加起来 12 看着没错，但两份各说一半，改的时候
                // 谁也说不清哪个归谁（实测这一段上下加起来也没跟别人对齐）。
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, AppSpace.md),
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
                // 顶 0：组间距已经由上一段的底 12 给过了，这里再给一份就是两重。
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.card,
                    0,
                    AppSpace.card,
                    AppSpace.pair,
                  ),
                  child: Text(
                    '主题色',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.card,
                    0,
                    AppSpace.card,
                    AppSpace.md,
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < kSeedColors.length; i++)
                        // 1.9.124（U19b）：动态取色开着时六色点让位——不是隐藏，
                        // 是压到 35% 并停止响应。藏起来会让人以为主题色功能没了；
                        // 留着能点又会"点了不动"（U17 那个坑正是"开关亮了界面没变"）。
                        Opacity(
                          opacity: s.dynamicColor ? 0.35 : 1,
                          child: M3ETooltip(
                            message: s.dynamicColor
                                ? kSeedColors[i].$2 + '（跟着壁纸走，暂时不生效）'
                                : kSeedColors[i].$2,
                            child: AppTappable(
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                              onTap: () {
                                if (s.dynamicColor) return;
                                _apply(s.copyWith(seedIndex: i));
                              },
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
                        ),
                    ],
                  ),
                ),
                // 1.9.124（U19b）：动态取色。位置紧贴六色点——它和那六枚是同一
                // 件事的两种来源，挨着放才读得懂"二选一"。
                //
                // 副标题按**实际能力**写：Android 12 以下、桌面端这套系统色根本
                // 给不出来，只说"跟随壁纸"会让人拨了开关发现什么都没变。
                AppSwitchTile(
                  leading: Icon(
                    Icons.palette_outlined,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: const Text('跟随壁纸取色'),
                  subtitle: Text(_dynamicSubtitle(s)),
                  value: s.dynamicColor,
                  onChanged: _systemColorAvailable == true
                      ? (v) => _apply(s.copyWith(dynamicColor: v))
                      : null,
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
                    // 1.9.119：写生效值，不写滑块值（见 build 顶部那段注释）。
                    (effective * 100).round().toString() + '%',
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
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.card,
                    0,
                    AppSpace.card,
                    AppSpace.pair,
                  ),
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
                // 系统那档更大时，滑块往下拖是看不出变化的（合成规则取较大者）。
                // 不解释一句，用户会以为滑块没生效——这行只在真不一致时出现。
                if (systemScale > s.textScale + 0.001)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.card,
                      0,
                      AppSpace.card,
                      AppSpace.md,
                    ),
                    child: Text(
                      '系统字号 ' +
                          (systemScale * 100).round().toString() +
                          '%，这里按较大的那个显示',
                      style: TextStyle(
                        fontSize: AppType.caption,
                        height: 1.35,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                const M3EDivider(),
                // 1.9.120（U19a）：纯黑纸。
                //
                // 副标题据实说明生不生效：浅色下这个开关存着但不改变观感，
                // 不写清楚就是"点了一个看起来该生效的东西，什么都没发生"
                // ——U17 主题色踩的就是这个坑。
                AppSwitchTile(
                  leading: Icon(Icons.contrast, color: scheme.onSurfaceVariant),
                  title: const Text('纯黑背景'),
                  subtitle: Text(
                    Theme.of(context).brightness == Brightness.dark
                        ? '黑底不发光，OLED 更省电'
                        : '只在深色模式下生效',
                  ),
                  value: s.pureBlack,
                  onChanged: (v) => _apply(s.copyWith(pureBlack: v)),
                ),
                const M3EDivider(),
                // 1.9.120（U19d）：半透毛玻璃。
                AppSwitchTile(
                  leading: Icon(
                    Icons.blur_linear,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: const Text('半透毛玻璃'),
                  // 被"减少视觉效果"压住时说清楚是谁在起作用，
                  // 不然这一行打开、底栏还是纯色，看起来就是开关坏了。
                  subtitle: Text(
                    s.reduceEffects
                        ? '已关闭：减少视觉效果开着'
                        : '底栏背后模糊，滑动时能透出封面'
                              '${s.pureBlackFor(Theme.of(context).brightness) ? '（黑底下加深）' : ''}',
                  ),
                  value: s.frostedGlass,
                  onChanged: (v) => _apply(s.copyWith(frostedGlass: v)),
                ),
                // 1.9.125：模糊强度，1~100 无极。
                //
                // 值本身就是 sigma，不做百分比换算——界面上写 20，代码里当 20 用。
                // 毛玻璃关着时滑块置灰但**值保留**：关掉再打开还是上次那一档，
                // 不会把用户调了半天的手感清掉。
                AppListTile(
                  leading: Icon(Icons.tune, color: scheme.onSurfaceVariant),
                  title: const Text('模糊强度'),
                  // 1.9.127（C4）：滑块禁用时要说清是谁按住的。
                  //
                  // 原来副标题恒为「40 以上基本看不出背后是什么」，而 `onChanged`
                  // 在毛玻璃关着 / 减少视觉效果开着时是 null——一条灰滑块配一句
                  // 讲手感的说明，看不出"为什么拖不动"，像是坏了。
                  // 三种状态各说一句，和上面「半透毛玻璃」那一行同一套写法。
                  subtitle: Text(
                    s.frostedGlassActive
                        ? '40 以上基本看不出背后是什么'
                        : s.reduceEffects
                        ? '已关闭：减少视觉效果开着'
                        : '毛玻璃没开，先打开上面那行才能调',
                  ),
                  trailing: Text(
                    s.glassBlur.toString(),
                    style: appRowSubtitle(context),
                  ),
                ),
                // 滑块同样不跟字号放大：见上方字号滑块那段注释（M3E 滑块在
                // 135% 下坐标换算会失准）。
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.card,
                    0,
                    AppSpace.card,
                    AppSpace.pair,
                  ),
                  child: MediaQuery.withNoTextScaling(
                    child: M3ESlider(
                      value: s.glassBlur.toDouble(),
                      min: 1,
                      max: 100,
                      label: s.glassBlur.toString(),
                      onChanged: s.frostedGlassActive
                          ? (v) => _apply(s.copyWith(glassBlur: v.round()))
                          : null,
                    ),
                  ),
                ),
                const M3EDivider(),
                // 1.9.125（U19c 拆出）：液态玻璃 = 玻璃面上那层"厚度"光。
                //
                // 与毛玻璃是两项独立的东西：光不依赖模糊。没开毛玻璃时底栏是
                // 实底，光只能读成一圈亮边，这一行副标题据实写，不静默忽略。
                AppSwitchTile(
                  leading: Icon(
                    Icons.auto_awesome_outlined,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: const Text('液态玻璃'),
                  subtitle: Text(
                    s.reduceEffects
                        ? '已关闭：减少视觉效果开着'
                        : s.frostedGlassActive
                        ? '玻璃面上的一圈光：内沿亮线 + 顶部内光'
                        : '没开毛玻璃，只剩一圈亮边',
                  ),
                  value: s.liquidGlass,
                  onChanged: (v) => _apply(s.copyWith(liquidGlass: v)),
                ),
                const M3EDivider(),
                // 1.9.77：也换回列表项了（同上）。开关仍然只由开关自己响应，
                // 整行不接管点击——跟烹饪模式那页一致。
                AppSwitchTile(
                  leading: Icon(Icons.blur_on, color: scheme.onSurfaceVariant),
                  title: const Text('减少视觉效果'),
                  subtitle: Text(
                    s.frostedGlass && !s.reduceEffects
                        ? '老机器可关掉毛玻璃（会一并关掉上面那项）'
                        : '老机器可关掉毛玻璃',
                  ),
                  value: s.reduceEffects,
                  onChanged: (v) => _apply(s.copyWith(reduceEffects: v)),
                ),
                const M3EDivider(),
                // 1.9.125：底栏形态。默认悬浮（1.9.85 起的现状），这一项是
                // 给"想要回传统 M3 那条通栏"的人留的出口。
                AppSwitchTile(
                  leading: Icon(
                    Icons.view_agenda_outlined,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: const Text('悬浮底栏'),
                  subtitle: Text(
                    s.floatingBar ? '浮起的胶囊，四周留白 + 投影' : '贴底通栏，M3 标准样式',
                  ),
                  value: s.floatingBar,
                  onChanged: (v) => _apply(s.copyWith(floatingBar: v)),
                ),
                const M3EDivider(),
                // 1.9.125：只有独立页吃这一项——详情页「加清单 / 开始烹饪」、
                // 烹饪模式「上一步 / 下一步」。选菜 / 采购清单是 tab 页，它们
                // 底下就是主壳胶囊，再浮一条会变成"双层下巴"，所以不受影响。
                AppSwitchTile(
                  leading: Icon(
                    Icons.smart_button_outlined,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: const Text('悬浮操作条'),
                  subtitle: Text(
                    s.floatActionBar
                        ? '详情页和烹饪模式的底部按钮，浮成一枚胶囊'
                        : '贴着页尾放，按钮直接落在纸上',
                  ),
                  value: s.floatActionBar,
                  onChanged: (v) => _apply(s.copyWith(floatActionBar: v)),
                ),
                const M3EDivider(),
                // 1.9.125：两处——首页「搜索 + 筛选胶囊」、设置页三个分组标题。
                AppSwitchTile(
                  leading: Icon(
                    Icons.vertical_align_top,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: const Text('顶部吸顶'),
                  subtitle: Text(
                    s.stickyHeaders ? '首页搜索条、设置分组标题，滚动时钉在顶栏下' : '跟着内容一起滚走',
                  ),
                  value: s.stickyHeaders,
                  onChanged: (v) => _apply(s.copyWith(stickyHeaders: v)),
                ),
              ],
            ),
          ),
          // 1.9.132：原来底部还有一截「菜谱列表 → 默认排序」下拉。
          // 首页右上角那枚排序菜单选完就写回 defaultSort（见 recipe_list_page
          // `_pickSort`），两处都改同一个值——设置页这一行是重复入口，
          // 已删。整页只管外观，标题也从「外观与列表」改成「外观」。
        ],
      ),
    );
  }
}
