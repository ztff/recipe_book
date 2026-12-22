import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_3_expressive/material_3_expressive.dart';

import 'platform/material_bridge.dart';

import 'core/app_settings.dart';
import 'core/bottom_bar_extent.dart';
import 'core/design_tokens.dart';
import 'core/diag.dart';
import 'core/link_recipe.dart';
import 'core/nav_intents.dart';
import 'core/nav_pages.dart';
import 'core/share_intake.dart';
import 'core/tab_visibility.dart';
import 'core/theme.dart';
import 'features/recipes/recipe_edit_page.dart';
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
    // 1.9.124（U19b）：动态取色。
    //
    // 包在这里而不是把系统色写进 AppSettings：它属于"这台机器此刻的壁纸"，
    // 换壁纸就变、换机就变，存进库没有意义，还会让「跟随系统」在另一台设备
    // 上显示成上一台的色。
    //
    // 代价是启动时多一次重建：DynamicColorBuilder 拿到色之后 setState 一次，
    // 整棵 MaterialApp 重排。只在头 1–2 帧发生，之后不再触发。
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        // 拿不到时两个都是 null（Android 12 以下、桌面端），seedFor 退回手选色。
        final system = lightDynamic?.primary ?? darkDynamic?.primary;
        return ValueListenableBuilder<AppSettings>(
          valueListenable: appSettings,
          builder: (context, s, _) {
            final seed = s.seedFor(system);
            return MaterialApp(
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
              // 1.9.120（U19a）：纯黑纸在 theme 里切，这里只负责把开关传下去。
              // 浅色那一支即使传了 true 也会被 appColorScheme 忽略（见那里的注释）。
              theme: buildTheme(
                Brightness.light,
                seed: s.seedColor,
                pureBlack: s.pureBlack,
              ),
              darkTheme: buildTheme(
                Brightness.dark,
                seed: s.seedColor,
                pureBlack: s.pureBlack,
              ),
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
                if (kDiagBuild) {
                  // 诊断包：记录每一个落进 Dart 的触摸（卡住时看还有没有指针事件）。
                  content = Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (e) => diag(
                      'PTR down p=' +
                          e.pointer.toString() +
                          ' at=(' +
                          e.position.dx.round().toString() +
                          ',' +
                          e.position.dy.round().toString() +
                          ')',
                    ),
                    onPointerUp: (e) => diag(
                      'PTR up p=' + e.pointer.toString(),
                    ),
                    onPointerCancel: (e) => diag(
                      'PTR cancel p=' + e.pointer.toString(),
                    ),
                    child: content,
                  );
                }
                // 1.7.39：在 Material 之上再套一层 Expressive 主题。
                // 这样两套树共存（Material 组件仍读 ThemeData，M3E 组件读 M3ETheme），
                // 组件可以逐页替换，中途每一版都能发；最后一版再摘掉 MaterialApp。
                if (kUseExpressiveTheme) {
                  content = M3ETheme(
                    data: buildExpressiveTheme(
                      Theme.of(context).brightness == Brightness.dark
                          ? Brightness.dark
                          : Brightness.light,
                      seed: seed,
                      pureBlack: s.pureBlack,
                    ),
                    child: content,
                  );
                }
                // 1.7.46：状态栏图标色在这里兜底。M3E 的顶栏不像 Material 的 AppBar 那样
                // 自己声明 SystemUiOverlayStyle，所以没有顶栏的页（或刚从别处返回）图标会
                // 一直是白的，压在浅色底上就看不见。逐页里更靠内的声明仍然优先
                // （比如详情页封面展开时换成白图标）。
                return AnnotatedRegion<SystemUiOverlayStyle>(
                  value: dark
                      ? SystemUiOverlayStyle.light
                      : SystemUiOverlayStyle.dark,
                  // 1.8.92：纸纹铺在最底下，页面自己透明（见 buildTheme 的
                  // scaffoldBackgroundColor），纹路才能从每页的空白处透出来。
                  child: Stack(
                    children: [
                      // 1.9.120：纯黑纸上不画纤维（理由见 PaperTexture.showFiber）。
                      Positioned.fill(
                        child: PaperTexture(
                          showFiber: !s.pureBlackFor(
                            Theme.of(context).brightness,
                          ),
                        ),
                      ),
                      content,
                    ],
                  ),
                );
              },
              home: HomeShell(key: appHomeKey),
            );
          },
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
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
    diag('home.initState shareLen=' + (incomingShare.value?.length ?? -1).toString());
    WidgetsBinding.instance.addObserver(this);
    recipeSearchRequests.addListener(_onRecipeSearchRequested);
    pickTabRequests.addListener(_onPickTabRequested);
    recipesTabRequests.addListener(_onRecipesTabRequested);
    // 1.9.129：系统「分享」进来的链接（冷启动可能在 initState 之前就写进来了）
    incomingShare.addListener(_onShareRequested);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onShareRequested());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    diag('lifecycle ' + state.toString());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    recipeSearchRequests.removeListener(_onRecipeSearchRequested);
    pickTabRequests.removeListener(_onPickTabRequested);
    recipesTabRequests.removeListener(_onRecipesTabRequested);
    incomingShare.removeListener(_onShareRequested);
    super.dispose();
  }

  /// 1.9.129：别的 App 点「分享 → 我的食谱」送进来的文本。
  /// 认得出下厨房 / 懒饭 / 豆果 / 美食杰 / 日日煮 / 小红书链接就直接开新建菜谱页并自动导入；认不出给一句提示。
  void _onShareRequested() {
    final text = incomingShare.value;
    if (!mounted || text == null) return;
    incomingShare.value = null; // 消费掉，避免同一段文本再触发一次
    final link = sharedRecipeLink(text);
    diag('share.requested link=${link != null} len=${text.length}');
    if (link == null) {
      appSnack(
        isWechatMiniProgramLink(text)
            ? kWechatMiniProgramLinkHint
            : '分享的文字里没认出下厨房/懒饭/豆果/美食杰/日日煮/小红书菜谱链接',
        context: context,
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RecipeEditPage(initialLink: text)),
    );
    diag('share.pushed edit page');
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

  /// 底栏实测高度（含底部留白与手势条）。
  ///
  /// 为什么量而不是算：底栏是 M3E 的 NavigationBar，高由"图标 + 间距 + 标签"
  /// 自然算出来；135% 字号下是 70 多，100% 下是 66。写死一个值，字号一大
  /// 就会把最后一条内容压在胶囊底下——1.9.121 开了 extendBody 之后这个洞
  /// 会直接暴露给用户。
  static const double _barExtentFallback = 76;
  double _barExtent = _barExtentFallback;
  final GlobalKey _barKey = GlobalKey();
  bool _measureScheduled = false;

  /// 每帧最多排一次测量；post-frame 里读真尺寸，变了才 setState。
  void _scheduleMeasureBar() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final box = _barKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final h = box.size.height;
      if ((h - _barExtent).abs() < 0.5) return;
      setState(() => _barExtent = h);
    });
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
        return LayoutBuilder(
          builder: (context, constraints) {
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
                        child: Icon(
                          Icons.menu_book,
                          color: Theme.of(context).colorScheme.primary,
                        ),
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
            // 1.9.121：高度按**实测**报，不再写死 84——底栏是 M3E 的
            // NavigationBar，135% 字号下会从 72 长到 90 以上。
            _scheduleMeasureBar();
            return AppBottomBarInset(
              height: _barExtent,
              child: Scaffold(
                // 1.9.121：body 铺到胶囊底下，磨砂背后才有东西可糊。
                //
                // 1.9.120 的磨砂只能看到"底色变透"（实测 #231E18 → #191511），
                // 因为默认 `extendBody: false` 把 body 挤出底栏高度，列表根本
                // 滚不到胶囊后面，那层玻璃永远对着空白纸面。开了之后每个可滚
                // 页面底部留白必须换成 `listBottomClearanceOf(context)`，
                // 否则最后一条会被胶囊压住；选菜页还要把自己那条 68 高的操作条
                // 抬到胶囊上方（见 pick_tab_page.dart）。
                extendBody: true,
                body: BottomBarExtent(
                  height: _barExtent,
                  child: TabFade(
                    index: index,
                    child: IndexedStack(index: index, children: pages),
                  ),
                ),
                // 1.9.85 A3：底栏从"贴底一条带"变成"浮起来的一枚胶囊"。
                // 1.9.120：收窄压矮（U18）+ 可选磨砂（U19d）。
                // 1.9.125：形态可切回贴底通栏（floatingBar）、模糊强度可调
                // （glassBlur）、玻璃面那层光独立开关（liquidGlass）。
                // 三个 getter 都在 AppSettings 里判完了 reduceEffects 的降级，
                // 页面里不许再拼一次 `xxx && !reduceEffects`。
                bottomNavigationBar: KeyedSubtree(
                  key: _barKey,
                  child: AppFloatingBottomBar(
                    frosted: s.frostedGlassActive,
                    liquid: s.liquidGlassActive,
                    sigma: s.glassSigma,
                    floating: s.floatingBar,
                    onBlackPaper: s.pureBlackFor(Theme.of(context).brightness),
                    child: M3ENavigationBar(
                      backgroundColor: Colors.transparent,
                      // 1.9.122：胶囊里那圈过大的上下留白，两个来源都要断掉。
                      //
                      // `safeArea`: 外层 AppFloatingBottomBar 已经加过
                      // `MediaQuery.viewPaddingOf().bottom`（24dp）让过手势条，
                      // 这里默认的 `true` 会问同一个 `View.viewPadding.bottom`
                      // 再让一次，而且是加在 NavigationBar **内部**的底部——
                      // 那 24dp 全堆在文字下方，实测文字下留白 40.8dp、上 54.5dp，
                      // 上下比例是反的。安全区只该让一次，归外层管。
                      safeArea: false,
                      // `size`: 默认的 medium 是 M3 的 baseline 档，上下各多出
                      // 8dp 的 baselineExtraPadding（共 16dp）。浮起来的胶囊
                      // 不是贴底通栏，该用 flexible 档（small，即 heightSmall 64）。
                      // 两处合起来：135% 字号下 110 → 70，100% 下 104 → 64。
                      //
                      // 1.9.125：贴底通栏反过来要回 medium（80）——那才是普通 M3
                      // NavigationBar 的高度，用 small 会显得又扁又不像导航栏。
                      size: s.floatingBar
                          ? M3ENavBarSize.small
                          : M3ENavBarSize.medium,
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
              ),
            );
          },
        );
      },
    );
  }
}
