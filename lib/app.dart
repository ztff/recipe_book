import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_3_expressive/material_3_expressive.dart';
import 'platform/material_bridge.dart';

import 'core/app_settings.dart';
import 'core/design_tokens.dart';
import 'core/nav_intents.dart';
import 'core/nav_pages.dart';
import 'core/tab_visibility.dart';
import 'core/theme.dart';
import 'features/recipes/recipe_list_page.dart';
import 'features/settings/settings_page.dart';
import 'features/shopping/pick_tab_page.dart';
import 'features/stats/stats_page.dart';
import 'widgets/app_feedback.dart';
import 'widgets/bottom_bar.dart';
import 'widgets/paper_texture.dart';
import 'widgets/tab_fade.dart';

/// 全局提示通道：后台线程（比如收到别人发来的菜谱）也能弹一条提示。
///
/// 1.7.41 起提示条换成 M3E 的 Snackbar，它挂在根导航的 Overlay 上，
/// 所以这里改用 [rootNavigatorKey]（见 app_feedback.dart）。
class RecipeApp extends StatelessWidget {
  const RecipeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: appSettings,
      builder: (context, s, _) => MaterialApp(
        title: '我的食谱',
        debugShowCheckedModeBanner: false,
        navigatorKey: rootNavigatorKey,
        // 1.9.114：界面全是中文，但之前没声明 locale，framework 那几句
        // 自带语义只能落在英文——读屏在弹窗遮罩上念「Dismiss」、在食材抽屉
        // 的拖手柄上念「Collapsed, Drag handle」，文本选择菜单也是英文。
        // 只影响 framework 自带的这些串，页面里的中文一个字不动。
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        theme: buildTheme(Brightness.light, seed: s.seedColor),
        darkTheme: buildTheme(Brightness.dark, seed: s.seedColor),
        themeMode: s.flutterMode,
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          final dark = Theme.of(context).brightness == Brightness.dark;
          // 1.9.99：以前这里直接 `TextScaler.linear(s.textScale)`，是**替换**
          // 系统字号而不是叠加。Android 把系统字体调到 150% 的用户，进这个 App
          // 看到的是 100%——无障碍设置整个失效（当初这么写是为了修 1.7.42
          // 「135% 下滑块拖不回来」，方向对，但一刀切过头了）。
          //
          // 合成规则（取较大的那个、上限 1.35）在 effectiveTextScale 里，
          // 见 core/app_settings.dart，那里有完整理由和单测。
          final scale = effectiveTextScale(
            s.textScale,
            mq.textScaler.scale(1.0),
          );
          Widget content = MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear(scale)),
            child: child ?? const SizedBox.shrink(),
          );
          // 1.7.39：在 Material 之上再套一层 Expressive 主题。
          // 这样两套树共存（Material 组件仍读 ThemeData，M3E 组件读 M3ETheme），
          // 组件可以逐页替换，中途每一版都能发；最后一版再摘掉 MaterialApp。
          if (kUseExpressiveTheme) {
            content = M3ETheme(
              data: buildExpressiveTheme(
                Theme.of(context).brightness == Brightness.dark
                    ? Brightness.dark
                    : Brightness.light,
                seed: s.seedColor,
              ),
              child: content,
            );
          }
          // 1.7.46：状态栏图标色在这里兜底。M3E 的顶栏不像 Material 的 AppBar 那样
          // 自己声明 SystemUiOverlayStyle，所以没有顶栏的页（或刚从别处返回）图标会
          // 一直是白的，压在浅色底上就看不见。逐页里更靠内的声明仍然优先
          // （比如详情页封面展开时换成白图标）。
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
            // 1.8.92：纸纹铺在最底下，页面自己透明（见 buildTheme 的
            // scaffoldBackgroundColor），纹路才能从每页的空白处透出来。
            child: Stack(
              children: [
                const Positioned.fill(child: PaperTexture()),
                content,
              ],
            ),
          );
        },
        home: HomeShell(key: appHomeKey),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// 记的是「当前停在哪个页面」而不是下标——设置里调完顺序，
  /// 下标会变，页面不该跟着跳到别人身上。
  NavPage _current = NavPage.recipes;

  Widget _pageFor(NavPage p) => switch (p) {
        NavPage.recipes => const RecipeListPage(),
        NavPage.pick => const PickTabPage(),
        NavPage.stats => const StatsPage(),
        NavPage.settings => const SettingsPage(),
      };

  @override
  void initState() {
    super.initState();
    recipeSearchRequests.addListener(_onRecipeSearchRequested);
    pickTabRequests.addListener(_onPickTabRequested);
    recipesTabRequests.addListener(_onRecipesTabRequested);
  }

  @override
  void dispose() {
    recipeSearchRequests.removeListener(_onRecipeSearchRequested);
    pickTabRequests.removeListener(_onPickTabRequested);
    recipesTabRequests.removeListener(_onRecipesTabRequested);
    super.dispose();
  }

  /// 选菜页点「搜菜谱」：切到菜谱页，菜谱页自己会把搜索框聚焦。
  /// 菜谱页常驻在 IndexedStack 里，切换后仍在树上，所以监听放在它那边。
  void _onRecipeSearchRequested() {
    if (!mounted || _current == NavPage.recipes) return;
    setState(() => _current = NavPage.recipes);
  }

  /// 统计页空态卡：切到选菜页（"去做第一道菜"）。
  void _onPickTabRequested() {
    if (!mounted || _current == NavPage.pick) return;
    setState(() => _current = NavPage.pick);
  }

  /// 统计页空态卡：一道菜都没有时切到菜谱页（"记第一道菜"）。
  void _onRecipesTabRequested() {
    if (!mounted || _current == NavPage.recipes) return;
    setState(() => _current = NavPage.recipes);
  }

  /// 1.9.101：整个 build 挂在 `ValueListenableBuilder<AppSettings>` 下面，
  /// 也就是说拖一次字号滑块（每跨一档就 notify 一次）都会把四个 tab 的包装层
  /// 重新构造一遍。页面自己都是 `const`、Element 会被复用，但
  /// `TabVisibility` / `KeyedSubtree` 这两层每帧都是新对象。
  /// 把「页面 + 固定 key」这一层缓存住，只有导航顺序真的变了才重建。
  List<NavPage>? _pagesOrder;
  List<Widget>? _pagesCache;

  List<Widget> _buildPages(List<NavPage> order, int index) {
    final cached = _pagesCache;
    if (cached == null || !_sameOrder(_pagesOrder!, order)) {
      _pagesOrder = List<NavPage>.of(order);
      _pagesCache = [
        for (final p in order)
          KeyedSubtree(key: ValueKey(p.name), child: _pageFor(p)),
      ];
    }
    final pages = _pagesCache!;
    return [
      for (var i = 0; i < pages.length; i++)
        TabVisibility(visible: i == index, child: pages[i]),
    ];
  }

  bool _sameOrder(List<NavPage> a, List<NavPage> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: appSettings,
      builder: (context, s, _) {
        final order = s.navOrder.isEmpty ? kDefaultNavOrder : s.navOrder;
        final index = order.contains(_current) ? order.indexOf(_current) : 0;
        // 每个页面挂固定 key：调完顺序换了位置，状态（搜索词、已选菜）也能接上。
        // 外面再套一层 TabVisibility：IndexedStack 里切走的页面不 dispose，
        // 页面深处的动画（统计数字）靠它判断"用户刚进来"。
        final pages = _buildPages(order, index);
        return LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          if (wide) {
            return Scaffold(
              body: Row(
                children: [
                  M3ENavigationRail(
                    selectedIndex: index,
                    onDestinationSelected: (i) =>
                        setState(() => _current = order[i]),
                    labelBehavior: M3ENavigationRailLabelBehavior.alwaysShow,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Icon(Icons.menu_book,
                          color: Theme.of(context).colorScheme.primary),
                    ),
                    sections: [
                      M3ENavigationRailSection(
                        destinations: [
                          for (final p in order)
                            M3ENavigationRailDestination(
                              icon: Icon(navPageIcon(p)),
                              selectedIcon: Icon(navPageSelectedIcon(p)),
                              label: navPageLabel(p),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const M3EDivider(axis: M3EDividerAxis.vertical),
                  Expanded(
                    child: TabFade(
                      index: index,
                      child: IndexedStack(index: index, children: pages),
                    ),
                  ),
                ],
              ),
            );
          }
          // 底栏是导航栏时，提示条要让开它（1.7.42：提示条原来会压在导航栏上）。
          return AppBottomBarInset(
            height: AppSpace.navBarInset,
            child: Scaffold(
            body: TabFade(
              index: index,
              child: IndexedStack(index: index, children: pages),
            ),
            // 1.9.85 A3：底栏从"贴底一条带"变成"浮起来的一枚胶囊"。
            // 细节（留白 / 圆角 / 底色 / 为什么不做模糊）都在 AppFloatingBottomBar 里。
            bottomNavigationBar: AppFloatingBottomBar(
              child: M3ENavigationBar(
                backgroundColor: Colors.transparent,
                selectedIndex: index,
                onDestinationSelected: (i) =>
                    setState(() => _current = order[i]),
                destinations: [
                  for (final p in order)
                    M3ENavigationBarDestination(
                      icon: Icon(navPageIcon(p)),
                      selectedIcon: Icon(navPageSelectedIcon(p)),
                      label: navPageLabel(p),
                    ),
                ],
              ),
            ),
          ),
          );
        });
      },
    );
  }
}
