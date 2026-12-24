import '../../platform/material_bridge.dart';

import '../../core/app_settings.dart';
import '../../core/backup.dart';
import '../../core/diag.dart';
import '../../core/design_tokens.dart';
import '../../core/bottom_bar_extent.dart';
import '../../core/nav_pages.dart';
import '../../data/db_holder.dart';
import 'about_settings_page.dart';
import 'appearance_settings_page.dart';
import 'cook_settings_page.dart';
import 'data_settings_page.dart';
import 'nav_order_settings_page.dart';
import 'recognition_settings_page.dart';
import 'settings_common.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import '../../widgets/app_bars.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/scroll_shade.dart';
import '../../widgets/app_sticky_header.dart';

/// 设置首页：分组标签 + 行 + 一根发丝线，没有卡片容器（1.8.92 / P4）。
///
/// 之前每页入口都装在一张大卡里，卡里再套 1px 分隔线——卡片的圆角和分隔
/// 线在说同一件事（"这是边界"），说两遍就是噪音。现在把卡片整个去掉：
/// 分组靠 28 的间距和一行灰标签区分，行与行之间只留一根发丝线。
///
/// 行高按框架给到 56（副标题会让行自然变高），左边文字上下两行、右边一个
/// 箭头，控件不再摆一排图标——设置页里图标和文字讲的是同一件事。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  int _recipeCount = 0;
  int _cookCount = 0;
  int _images = 0;
  DateTime? _lastBackup;

  @override
  void initState() {
    super.initState();
    _reload();
    // 1.9.115：别处改了设置也要跟着变。这一页原来只在「从二级页返回」时刷新，
    // 而列表页手选排序会写回默认排序——那边改的，切回设置页还是旧的那句
    // 「默认排序 最近更新」，等于白记。
    appSettings.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    appSettings.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() {
    if (mounted) setState(() {});
  }

  /// 从二级页返回时刷新统计：那边可能导入了备份、清空了数据。
  void _reload() {
    // 按数据库引用数算，不是目录文件数：备份里只打被引用的，
    // 两个数字要能对上，不然看到「图片 30」而备份只有 28 会把人搞糊涂。
    // 三次查询放在同一个 try 里：导入时连接会被短暂关掉，这期间一旦重建
    // 页面，没包住的那次查询会直接把 build 抛崩（红屏）。
    var recipes = 0;
    var cooks = 0;
    var images = 0;
    DateTime? last;
    try {
      final rows = appDb.allRecipes();
      recipes = rows.length;
      cooks = rows.fold<int>(0, (s, r) => s + r.cookCount);
      images = appDb.referencedImages().length;
      last = BackupService.lastAt(appDb.getSetting(BackupService.settingKey));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _recipeCount = recipes;
      _cookCount = cooks;
      _images = images;
      _lastBackup = last;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) _reload();
  }

  /// 1.9.130 诊断包专用：看最近运行日志（卡死前最后几步），可整段复制。
  Future<void> _openDiagLog() async {
    await showAppDialog<void>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('诊断日志'),
        content: SizedBox(
          width: double.maxFinite,
          height: 380,
          child: SingleChildScrollView(
            reverse: true,
            child: SelectableText(
              diagTail(),
              style: Theme.of(c).textTheme.bodySmall?.copyWith(height: 1.35),
            ),
          ),
        ),
        actions: [
          AppTextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: diagTail()));
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('复制全部'),
          ),
          AppTextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = appSettings.value;
    final themeLabel = switch (s.themeMode) {
      AppThemeMode.system => '跟随系统',
      AppThemeMode.light => '浅色',
      AppThemeMode.dark => '深色',
    };
    final cookTags = <String>[
      if (s.keepAwake) '常亮',
      if (s.timerSound) '响铃',
      if (s.timerVibrate) '震动',
    ];
    // 1.9.123：这行过去写 s.textScale（滑块的值），可实际渲染取的是
    // 「App 设定」和「系统字号」里较大的那个。系统 135%、App 130% 时，
    // 副标题写 130%、字却按 135% 排——和外观页行尾的口径打架（那边早就
    // 改成了生效值）。这里同样写生效值，两处才对得上。
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1);
    return Scaffold(
      appBar: appTabBar(context, title: '设置'),
      body: ScrollShade(
        // 1.9.125：分组标题改成滚动时钉住（`stickyHeaders`）。原来是
        // ListView + 一整条 `_group`（灰标签和行焊在同一个 Column 里），
        // 钉不住——Flutter 只能钉 sliver 的边界，钉不了 Column 的某个孩子。
        // 所以拆成「pinned 标题 sliver + 行块 sliver」两条一组。
        child: CustomScrollView(
          slivers: [
            // 顶部三格：只是数字，不是卡片。
            SliverPadding(
              // 1.9.121：主壳 extendBody 之后，最后一组要能被完整推到胶囊上方。
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                AppSpace.sm,
                AppSpace.page,
                0,
              ),
              sliver: SliverToBoxAdapter(
                child: Padding(
                  // 1.9.126（U20q）：16 → 4。
                  //
                  // 统计三格到「界面」原来是 16 + 组标题自带的 24 上白 + 标签高 + 8
                  // ≈ 67dp，而组与组之间只有 ≈ 51。第一节凭空多出小半行，
                  // 浅色下读起来像"统计和界面之间还藏着一条没画出来的分隔"。
                  // 收到 4 之后两处齐平——三格是页头的一部分，不是独立一段。
                  padding: const EdgeInsets.only(bottom: AppSpace.xs),
                  child: Row(
                    children: [
                      _stat(context, '菜谱', _recipeCount),
                      _stat(context, '图片', _images),
                      _stat(context, '做菜记录', _cookCount),
                    ],
                  ),
                ),
              ),
            ),
            ..._groupSlivers(context, '界面', [
              _Entry(
                // 1.9.132：改名为「外观」——「列表默认排序」那一段已删（和首页
                // 右上角排序菜单重复），这一页只管外观；副标题同步去掉排序名。
                '外观',
                themeLabel +
                    ' · 字号 ' +
                    (effectiveScale * 100).round().toString() +
                    '%',
                () => _open(const AppearanceSettingsPage()),
              ),
              _Entry(
                '烹饪模式',
                cookTags.isEmpty ? '都没有开' : cookTags.join(' · '),
                () => _open(const CookSettingsPage()),
              ),
              _Entry(
                '底部导航栏',
                '顺序：' +
                    [for (final p in s.navOrder) navPageLabel(p)].join(' · '),
                () => _open(const NavOrderSettingsPage()),
              ),
            ]),
            ..._groupSlivers(context, '数据', [
              _Entry(
                '数据与备份',
                // 1.8.92：副标题只留"什么时候备份过"，导入/导出的说明在二级页里，
                // 挤在这行末尾会被截成「… 导入 / 导出 …」。
                // 1.9.75：日期跟二级页一样用短日期——同一个"上次备份"在两页看到
                // 两种写法（一处带年份、一处不带）是没道理的。
                _lastBackup == null
                    ? '还没备份过'
                    : '上次备份 ' + fmtTimeShort(_lastBackup!),
                () => _open(const DataSettingsPage()),
              ),
              _Entry(
                '识别',
                '识别规则、重新套用、导出识别记录',
                () => _open(const RecognitionSettingsPage()),
              ),
            ]),
            ..._groupSlivers(context, '其他', [
              if (kDiagBuild)
                _Entry(
                  '诊断日志',
                  '仅诊断包：最近运行记录，可复制',
                  _openDiagLog,
                ),
              _Entry(
                '关于',
                '版本、获取更新与数据说明',
                () => _open(const AboutSettingsPage()),
              ),
            ]),
            SliverPadding(
              padding: EdgeInsets.only(bottom: listBottomClearanceOf(context)),
              sliver: SliverToBoxAdapter(
                child: const AppNote(
                  '所有数据只存在这台手机上，不上传。',
                  // 20 是页面边距（原来挂在 ListView 的 padding 上），4 是
                  // 这句注释自己往里缩的那一点。
                  padding: EdgeInsets.only(
                    left: AppSpace.page + 4,
                    right: AppSpace.page,
                    top: AppSpace.xl,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 一组设置：灰标签 + 若干行，行间一根 1px 发丝线，外面不套卡片。
  ///
  /// 1.9.125：拆成两条 sliver —— 标题单独成一条 `SliverPersistentHeader`
  /// （滚动时贴在顶栏下面），行块跟着滚。拆开是钉住的前提：Flutter 只能
  /// 钉 sliver 的边界，钉不住 Column 里的某个孩子。
  ///
  /// 标题给两档高度：`maxExtent` 带 24 的上白，`minExtent` 只有字。钉住之后
  /// 那段上白会被自己吃掉、标题滑到顶栏下沿停住。不折的话三个标题每个都留
  /// 24dp 空，一屏要少一行。
  List<Widget> _groupSlivers(
    BuildContext context,
    String title,
    List<_Entry> entries,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final labelHeight = MediaQuery.textScalerOf(context)
        .scale(AppType.label * 1.25);
    return [
      SliverPersistentHeader(
        pinned: stickyHeadersOf(context),
        delegate: AppStickyHeaderDelegate(
          minExtent: labelHeight + AppSpace.sm,
          maxExtent: AppSpace.groupTop + labelHeight + AppSpace.sm,
          surface: scheme.surface,
          // 渐隐会把下一行（也就是这组的第一行）标题漂白，这里不要。
          fade: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.page,
              0,
              AppSpace.page,
              AppSpace.sm,
            ),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(
                title,
                style: TextStyle(
                  fontSize: AppType.label,
                  height: 1.25,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 1.2,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0)
                  // 发丝线：1px，颜色是描边的 60%，刚好能分开两行又不画成表格。
                  Container(
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                _row(context, entries[i]),
              ],
            ],
          ),
        ),
      ),
    ];
  }

  Widget _row(BuildContext context, _Entry e) {
    final scheme = Theme.of(context).colorScheme;
    // 1.9.115：每行自成一个语义容器。以前这些行只是裸的 Text，语义树里会被
    // 邻接节点吞掉——`uiautomator dump` 里「其他」分组标题和「关于」那行是
    // 同一个节点，读屏念成「其他 关于 版本、获取更新与数据说明」，听不出
    // 哪是分组、哪是可点的行。整行一句 label + excludeSemantics 之后就分开
    // 了，和二级页 AppListTile 的语义写法一致。
    final row = InkWell(
      onTap: e.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      e.title,
                      // 1.9.67：跟二级页的设置行（M3E 列表）读齐——每行标题只有
                      // 一档 16，不再是这里 15、二级页 16 的"缩小版"。
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: AppSpace.titleGap),
                    Text(
                      e.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: appRowSubtitle(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      label: e.title + '，' + e.subtitle,
      button: true,
      container: true,
      excludeSemantics: true,
      child: row,
    );
  }

  Widget _stat(BuildContext context, String label, int value) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value.toString(),
            style: TextStyle(
              fontSize: AppType.title,
              height: AppType.titleHeight,
              fontWeight: AppType.titleWeight,
              letterSpacing: -0.2,
              color: scheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: AppSpace.titleGap),
          Text(
            label,
            style: TextStyle(
              fontSize: AppType.label,
              fontWeight: FontWeight.w500,
              letterSpacing: 1.2,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// 设置页的一行：标题 + 副标题 + 要打开的页面。
class _Entry {
  _Entry(this.title, this.subtitle, this.onTap);
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}
