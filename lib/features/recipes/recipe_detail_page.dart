import 'dart:io';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_3_expressive/material_3_expressive.dart';
import '../../platform/material_bridge.dart';

import '../../core/constants.dart';
import '../../core/dish_kind.dart';
import '../../core/paths.dart';
import '../../data/image_store.dart';
import '../../widgets/photo_viewer.dart';
import '../../core/pick_image.dart';
import '../../core/servings_scale.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../cook/cook_mode_page.dart';
import '../shopping/shopping_actions.dart';
import 'recipe_edit_page.dart';
import 'lan_share_sheet.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_bars.dart';

class RecipeDetailPage extends StatefulWidget {
  const RecipeDetailPage({super.key, required this.recipeId});

  final int recipeId;

  @override
  State<RecipeDetailPage> createState() => _RecipeDetailPageState();
}

class _RecipeDetailPageState extends State<RecipeDetailPage> {
  RecipeDetail? _detail;

  /// 份量缩放。null 表示按菜谱原始份量显示；退出页面就丢，
  /// 数据库里的配方永远不动。
  int? _servingsOverride;

  int get _shownServings => _servingsOverride ?? _detail?.recipe.servings ?? 2;

  /// 有封面图、且封面还没收起来时，状态栏压在图上，要用白色图标；
  /// 收起后（或者根本没图）回到深色图标。不自己声明的话，页面没有
  /// AppBar 就没人管状态栏样式，会留成白色图标压在米色底上 ── 看不见。
  bool _lightStatusIcons = false;

  void _syncStatusIcons(bool light) {
    if (_lightStatusIcons == light) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _lightStatusIcons == light) return;
      setState(() => _lightStatusIcons = light);
    });
  }

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _detail = appDb.detail(widget.recipeId);
      _servingsOverride = null;
    });
  }

  void _bumpServings(int delta) {
    final base = _detail?.recipe.servings ?? 2;
    final next = (_shownServings + delta).clamp(kMinServings, kMaxServings);
    setState(() {
      // 转回原始份量就清掉覆盖值，避免显示「2 人份」却是被换算过的状态
      _servingsOverride = next == base ? null : next;
    });
  }

  Future<void> _edit() async {
    final savedId = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => RecipeEditPage(recipeId: widget.recipeId),
      ),
    );
    if (savedId != null && mounted) _reload();
  }

  Future<void> _delete() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('删除这道菜？'),
        content: const Text('食材、步骤和做菜记录会一起删掉，不能恢复。'),
        actions: [
          AppTextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final imgs = appDb.deleteRecipe(widget.recipeId);
      for (final n in imgs) {
        await deleteImageQuietly(n);
      }
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    if (d == null) {
      return Scaffold(
        appBar: appTopBar(context, title: '菜谱'),
        body: const Center(child: Text('这道菜已被删除')),
      );
    }
    final r = d.recipe;
    final scheme = Theme.of(context).colorScheme;
    final hasImage = r.imagePath != null && r.imagePath!.isNotEmpty;
    // 底栏（加清单 / 开始烹饪）内容高 52 + 上下 8/12，提示条要让开这 72。
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _lightStatusIcons
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: AppBottomBarInset(
        height: 72,
        child: Scaffold(
          body: CustomScrollView(
            slivers: [
              // 1.7.43 起不再用 Material 的 SliverAppBar。封面要的效果是
              // 「图铺在顶栏下面、上滑收成一条」，这里用一个自己写的
              // SliverPersistentHeader 实现：图在最底层，上面盖一层随滚动加深的
              // 面色 + 顶栏内容，收起后就是一条实底顶栏。
              SliverPersistentHeader(
                pinned: true,
                delegate: _CoverHeaderDelegate(
                  imagePath: hasImage ? imageFullPath(r.imagePath!) : null,
                  title: r.name,
                  topInset: MediaQuery.paddingOf(context).top,
                  surface: scheme.surface,
                  onSurface: scheme.onSurface,
                  onSurfaceVariant: scheme.onSurfaceVariant,
                  placeholder: scheme.surfaceContainerHighest,
                  onBack: () => Navigator.of(context).maybePop(),
                  onShare: () => showLanShareSheet(
                    context,
                    recipeId: widget.recipeId,
                    recipeName: r.name,
                  ),
                  onEdit: _edit,
                  onDelete: _delete,
                  onCoverTap: hasImage
                      ? () => showPhotoViewer(
                          context,
                          imageFullPath(r.imagePath!),
                          caption: r.name,
                        )
                      : null,
                  onLightBarChanged: _syncStatusIcons,
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.name,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                      ],
                    ),
                    if (r.description != null && r.description!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        r.description!,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _Meta(icon: Icons.restaurant, text: r.cuisine),
                        _Meta(
                          icon: Icons.local_fire_department_outlined,
                          text: r.taste,
                        ),
                        _Meta(
                          icon: Icons.schedule,
                          text: r.minutes.toString() + ' 分钟',
                        ),
                        _Meta(
                          icon: Icons.trending_up,
                          text: difficultyLabel(r.difficulty),
                        ),
                        _Meta(
                          icon: Icons.people_outline,
                          text: _shownServings.toString() + ' 人份',
                        ),
                        if (r.kind.isNotEmpty)
                          _Meta(
                            icon: Icons.local_dining_outlined,
                            text: dishKindLabel(
                              dishKindFromCode(r.kind) ?? DishKind.unknown,
                            ),
                          ),
                        if (r.cookCount > 0)
                          _Meta(
                            icon: Icons.repeat,
                            text: '做过 ' + r.cookCount.toString() + ' 次',
                          ),
                      ],
                    ),
                    if (r.tags.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in r.tags) AppAssistChip(label: Text(t)),
                        ],
                      ),
                    ],
                    const SizedBox(height: 20),
                    _sectionTitle(
                      context,
                      '食材',
                      icon: Icons.egg_alt_outlined,
                      trailing: _servingsStepper(context, d),
                    ),
                    const SizedBox(height: 8),
                    ..._ingredientGroups(context, d),
                    const SizedBox(height: 20),
                    _sectionTitle(
                      context,
                      '步骤',
                      icon: Icons.format_list_numbered,
                    ),
                    const SizedBox(height: 8),
                    ..._stepTiles(context, d),
                    if (r.tips != null && r.tips!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _sectionTitle(
                        context,
                        '小贴士',
                        icon: Icons.lightbulb_outline,
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          r.tips!.trim(),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                    if (d.logs.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _sectionTitle(context, '做过的记录', icon: Icons.history),
                      const SizedBox(height: 8),
                      for (final log in d.logs.take(5)) _logTile(context, log),
                    ],
                  ]),
                ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                AppOutlinedButton.icon(
                  onPressed: () => addRecipeToShopping(context, r),
                  icon: const Icon(Icons.add_shopping_cart),
                  label: const Text('加清单'),
                  height: 52,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppFilledButton.icon(
                    onPressed: d.steps.isEmpty
                        ? null
                        : () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => CookModePage(detail: d),
                              ),
                            );
                            if (mounted) _reload();
                          },
                    icon: const Icon(Icons.local_fire_department),
                    label: Text(d.steps.isEmpty ? '还没有步骤，先编辑' : '开始烹饪'),
                    height: 52,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(
    BuildContext context,
    String text, {
    IconData? icon,
    Widget? trailing,
  }) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 6),
        ],
        Text(text, style: Theme.of(context).textTheme.titleMedium),
        if (trailing != null) ...[const Spacer(), trailing],
      ],
    );
  }

  /// 食材标题右侧的份量调节。减到原始份量时把覆盖值清掉。
  Widget _servingsStepper(BuildContext context, RecipeDetail d) {
    final scheme = Theme.of(context).colorScheme;
    final base = d.recipe.servings;
    final cur = _shownServings;
    final changed = cur != base;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIconButton(
          dense: true,
          onPressed: cur > kMinServings ? () => _bumpServings(-1) : null,
          icon: const Icon(Icons.remove_circle_outline),
          tooltip: '减少份量',
        ),
        Text(
          cur.toString() + ' 人份',
          style:
              (changed
                      ? appTypeEmphasized(M3ETypeRole.labelLarge)
                      : Theme.of(context).textTheme.labelLarge!)
                  .copyWith(
                    color: changed ? scheme.primary : scheme.onSurfaceVariant,
                  ),
        ),
        if (changed)
          AppIconButton(
            dense: true,
            onPressed: () => setState(() => _servingsOverride = null),
            icon: const Icon(Icons.restart_alt),
            tooltip: '回到原始份量',
          ),
        AppIconButton(
          dense: true,
          onPressed: cur < kMaxServings ? () => _bumpServings(1) : null,
          icon: const Icon(Icons.add_circle_outline),
          tooltip: '增加份量',
        ),
      ],
    );
  }

  List<Widget> _ingredientGroups(BuildContext context, RecipeDetail d) {
    final widgets = <Widget>[];
    for (final g in kIngredientGroups) {
      final items = d.ingredients.where((i) => i.grp == g).toList();
      if (items.isEmpty) continue;
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Text(
            g,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: Theme.of(context).colorScheme.primary),
          ),
        ),
      );
      for (final i in items) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(child: Text(i.name)),
                Text(
                  scaledQtyText(
                    i.qty,
                    i.unit,
                    d.recipe.servings,
                    _shownServings,
                  ),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }
    if (widgets.isEmpty) {
      widgets.add(
        Text(
          '还没有食材',
          style: TextStyle(color: Theme.of(context).colorScheme.outline),
        ),
      );
    }
    return widgets;
  }

  List<Widget> _stepTiles(BuildContext context, RecipeDetail d) {
    if (d.steps.isEmpty) {
      return [
        Text(
          '还没有步骤',
          style: TextStyle(color: Theme.of(context).colorScheme.outline),
        ),
      ];
    }
    final scheme = Theme.of(context).colorScheme;
    return [
      for (var i = 0; i < d.steps.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  (i + 1).toString(),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.steps[i].text, style: const TextStyle(height: 1.45)),
                    if (d.steps[i].imagePath != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: GestureDetector(
                          onTap: () => showPhotoViewer(
                            context,
                            imageFullPath(d.steps[i].imagePath!),
                            caption: '第 ' + (i + 1).toString() + ' 步',
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.file(
                              imageFile(d.steps[i].imagePath!),
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                    if (d.steps[i].timerSeconds != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 14,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _fmt(d.steps[i].timerSeconds!),
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: scheme.primary),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ];
  }

  Widget _logTile(BuildContext context, CookLogRow log) {
    final rating = log.rating ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(
            log.cookedAt.toLocal().toString().substring(0, 16),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(width: 10),
          for (var i = 1; i <= 5; i++)
            Icon(
              i <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 15,
              color: i <= rating
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.outlineVariant,
            ),
          if (log.note != null && log.note!.isNotEmpty)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  log.note!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _fmt(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return m.toString().padLeft(2, '0') + ':' + s.toString().padLeft(2, '0');
  }
}

/// 详情页顶部那一排小胶囊（菜系 / 口味 / 时长 / 难度 / 份量）。
///
/// 1.7.43：以前这个是手画的实心胶囊，跟下面「标签」用的 M3E assist 胶囊
/// 一个填充一个描边，两套样式摆在一起很乱。现在统一走同一个外壳。
class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppAssistChip(
      leading: Icon(icon, size: 16, color: scheme.onSurfaceVariant),
      label: Text(text),
    );
  }
}

/// 详情页的顶栏 + 封面图（自己实现的一条 pinned sliver）。
///
/// Material 的 `SliverAppBar` 提供了 `flexibleSpace`，M3E 没有对应物；
/// 这里把两件事画在一起：底层是封面图，上面盖一层随滚动加深的面色，
/// 收起后只剩一条实底顶栏，图标和标题的颜色也跟着从白渐变到 onSurface。
class _CoverHeaderDelegate extends SliverPersistentHeaderDelegate {
  _CoverHeaderDelegate({
    required this.imagePath,
    required this.title,
    required this.topInset,
    required this.surface,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.placeholder,
    required this.onBack,
    required this.onShare,
    required this.onEdit,
    required this.onDelete,
    this.onCoverTap,
    this.onLightBarChanged,
  });

  final String? imagePath;
  final String title;
  final double topInset;
  final Color surface;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color placeholder;
  final VoidCallback onBack;
  final VoidCallback onShare;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onCoverTap;

  /// 顶栏底色在「图」和「实底」之间切换时通知外层换状态栏图标色。
  final ValueChanged<bool>? onLightBarChanged;

  static const double _toolbar = 56;
  static const double _cover = 200;

  @override
  double get minExtent => topInset + _toolbar;

  @override
  double get maxExtent => minExtent + (imagePath == null ? 0 : _cover);

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final double range = maxExtent - minExtent;
    final double t = range <= 0 ? 1.0 : (shrinkOffset / range).clamp(0.0, 1.0);
    // 半收起是个分界：之前白字压在图上（状态栏也用白图标），之后实底。
    onLightBarChanged?.call(imagePath != null && t < 0.5);
    // 展开时（t=0）压在图上，用白字；收起后回到正常的前景色。
    final Color titleColor = Color.lerp(const Color(0xFFFFFFFF), onSurface, t)!;
    final Color iconColor = Color.lerp(
      const Color(0xFFFFFFFF),
      onSurfaceVariant,
      t,
    )!;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (imagePath != null)
          GestureDetector(
            onTap: onCoverTap,
            child: Image.file(
              File(imagePath!),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => ColoredBox(color: placeholder),
            ),
          )
        else
          ColoredBox(color: surface),
        // 收起进度越高，这条越接近实底面色
        IgnorePointer(
          child: ColoredBox(color: surface.withValues(alpha: t)),
        ),
        // 图上的压暗渐变，只为保证白字看得清
        if (imagePath != null && t < 1)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: minExtent + 20,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF000000).withValues(alpha: 0.45 * (1 - t)),
                      const Color(0xFF000000).withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: minExtent,
          child: Padding(
            padding: EdgeInsets.only(top: topInset),
            child: Row(
              children: [
                const SizedBox(width: 4),
                AppIconButton(
                  icon: Icon(Icons.arrow_back, color: iconColor),
                  tooltip: '返回',
                  onPressed: onBack,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appTypeEmphasized(
                      M3ETypeRole.titleLarge,
                    ).copyWith(color: titleColor),
                  ),
                ),
                AppIconButton(
                  icon: Icon(Icons.share_outlined, color: iconColor),
                  tooltip: '发给附近设备',
                  onPressed: onShare,
                ),
                AppIconButton(
                  icon: Icon(Icons.edit_outlined, color: iconColor),
                  tooltip: '编辑',
                  onPressed: onEdit,
                ),
                AppIconButton(
                  icon: Icon(Icons.delete_outline, color: iconColor),
                  tooltip: '删除',
                  onPressed: onDelete,
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  bool shouldRebuild(covariant _CoverHeaderDelegate old) =>
      old.imagePath != imagePath ||
      old.title != title ||
      old.topInset != topInset ||
      old.surface != surface ||
      old.onSurface != onSurface ||
      old.onSurfaceVariant != onSurfaceVariant ||
      old.placeholder != placeholder;
}
