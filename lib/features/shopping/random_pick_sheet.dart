import '../../platform/material_bridge.dart';

import '../../core/dish_kind.dart';
import '../../core/design_tokens.dart';
import '../../data/image_store.dart';
import '../../core/random_pick.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/dish_glyph.dart';
import '../../widgets/app_surfaces.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// 「今天吃什么」：按口味权重随机挑几道，挑完可以直接拿去生成清单。
///
/// 返回挑中的菜（点「就这些」），关掉则是 null。
Future<List<RecipeRow>?> showRandomPickSheet(BuildContext context) {
  return M3EBottomSheet.show<List<RecipeRow>>(
    context,
    // 1.9.73：M3E 的弹层默认开在「半屏」（initialValue = collapsed），
    // 内容比半屏高时多出来的部分直接被裁——135% 字号下正好裁掉底部的
    // 「换一批 / 就这些」。这里直接开到内容高度（expanded）；内容仍超过
    // 屏高时由 _RandomPickSheet 里的滚动区兜住。
    initialValue: M3EBottomSheetValue.expanded,
    builder: (_) => const _RandomPickSheet(),
  );
}

class _RandomPickSheet extends StatefulWidget {
  const _RandomPickSheet();

  @override
  State<_RandomPickSheet> createState() => _RandomPickSheetState();
}

class _RandomPickSheetState extends State<_RandomPickSheet> {
  int _count = 3;
  bool _fastOnly = false;

  /// 荤素搭配：默认开。一桌菜至少一道肉、一道素，不然随机出来经常是三道肉。
  bool _balanced = true;
  List<RecipeRow> _result = const [];

  /// 荤素判定要读用料，判过的存着，别每次换一批都重新查库。
  final Map<int, DishKind> _kinds = {};

  /// 上一批的结果，「换一批」时尽量避开。
  Set<int> _lastIds = const {};

  @override
  void initState() {
    super.initState();
    _roll();
  }

  DishKind _kindOf(RecipeRow r) => _kinds.putIfAbsent(
    r.id,
    () => resolveDishKind(
      code: r.kind,
      name: r.name,
      ingredients: [for (final i in appDb.ingredientsOf(r.id)) i.name],
      tags: r.tags,
    ),
  );

  void _roll({bool avoidLast = false}) {
    final pool = appDb
        .allRecipes()
        .where((r) => !_fastOnly || r.minutes <= 30)
        .toList();
    final picked = pickRandomDishes(
      pool,
      _count,
      exclude: avoidLast ? _lastIds : const {},
      kindOf: _kindOf,
      balanced: _balanced,
    );
    setState(() {
      _result = picked;
      _lastIds = picked.map((r) => r.id).toSet();
    });
    // 1.9.101：荤素判定要读用料（一条同步 SQL）。原来第一次是在 build 里
    // 被 `_kindOf` 顺手触发的，等于让一帧的绘制去等磁盘。这里在 setState
    // 之前先判完，build 全程只读缓存。
    for (final r in picked) {
      _kindOf(r);
    }
  }

  /// 池子里某类不够时说明一声，别让人以为「荤素搭配」失效了。
  String? _shortage() {
    if (!_balanced) return null;
    final slots = balancedSlots(_count);
    if (slots.isEmpty) return null;
    final needMeat = slots.where((s) => s == DishKind.meat).length;
    final needVeg = slots.where((s) => s == DishKind.veg).length;
    final pool = appDb
        .allRecipes()
        .where((r) => !_fastOnly || r.minutes <= 30)
        .toList();
    final meat = pool.where((r) => _kindOf(r) == DishKind.meat).length;
    final veg = pool.where((r) => _kindOf(r) == DishKind.veg).length;
    if (meat < needMeat) {
      return '荤菜只有 ' +
          meat.toString() +
          ' 道，凑不满 ' +
          needMeat.toString() +
          ' 道荤，先按现有的给。';
    }
    if (veg < needVeg) {
      return '素菜只有 ' +
          veg.toString() +
          ' 道，凑不满 ' +
          needVeg.toString() +
          ' 道素，先按现有的给。';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = _result.isEmpty;
    // 1.9.73：弹层自身不兜高度（内容多高它就想多高，超出屏幕的部分直接被裁），
    // 所以这里自己给个上限：屏高的 86%。留下来的空间给滚动区，底部的
    // 「换一批 / 就这些」永远在屏内。
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1.7.46：抓手由 M3EBottomSheet 自己画，这里再画一条会出现两个。
              Row(
                children: [
                  Icon(Icons.casino_outlined, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text('今天吃什么', style: Theme.of(context).textTheme.titleLarge),
                  const Spacer(),
                  AppIconButton(
                    tooltip: '关掉',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              // 1.9.73：说明 + 胶囊 + 结果这一整块要能滚。135% 字号下
              // 标题 + 说明 + 两排胶囊 + 三道菜正好把弹层顶满，底部那排
              // 「换一批 / 就这些」被裁在屏幕外面（实拍 1.9.73 巡检第 16 页）。
              // 所以把上半截放进 Flexible + 滚动区，操作排固定在底部。
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1.9.73：这句是"这个弹层在干什么"的说明，按全 App 的两种写法之一
                      // 走 AppNote（13），不再手写 bodySmall（12）。
                      AppNote(
                        '按你的口味随机挑，最近刚做过的不太会重复。',
                        padding: const EdgeInsets.only(top: 2),
                      ),
                      const SizedBox(height: 10),
                      // 用 Wrap 不用横滑列表：几个 chip 正好占两行，不会被右边切掉一个
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final n in const [2, 3, 4, 5])
                            AppFilterChip(
                              label: Text(n.toString() + ' 道'),
                              selected: _count == n,
                              onSelected: (_) {
                                _count = n;
                                _roll();
                              },
                            ),
                          AppFilterChip(
                            label: const Text('只用 30 分钟内的'),
                            selected: _fastOnly,
                            onSelected: (v) {
                              _fastOnly = v;
                              _roll();
                            },
                          ),
                          AppFilterChip(
                            label: const Text('荤素搭配'),
                            selected: _balanced,
                            onSelected: (v) {
                              _balanced = v;
                              _roll();
                            },
                          ),
                        ],
                      ),
                      if (_shortage() case final String note)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            note,
                            style: TextStyle(
                              fontSize: AppType.caption,
                              color: scheme.tertiary,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      if (empty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: Text(
                              _fastOnly ? '没有 30 分钟内做完的菜' : '还没有菜谱，先去记一道',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        )
                      else
                        for (final r in _result) _resultTile(context, r),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  // 1.9.119：这一屏的焦糖只给「就这些」（把这一批收下的那一下）。
                  // 「换一批」是备选动作——不满意才点，和它并排还同色时，两个
                  // 都在喊"按我"，反而看不出主次。同 1.9.90 的「调整 / 框选」：
                  // 备选退回墨色，可点、有按压反馈，只是不当路标。
                  AppTextButton.icon(
                    onPressed: empty ? null : () => _roll(avoidLast: true),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('换一批'),
                    color: scheme.onSurface,
                  ),
                  const Spacer(),
                  AppFilledButton(
                    onPressed: empty
                        ? null
                        : () => Navigator.of(context).pop(_result),
                    child: const Text('就这些'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _resultTile(BuildContext context, RecipeRow r) {
    final scheme = Theme.of(context).colorScheme;
    final hasImage = hasCoverImage(r.imagePath);
    final done = r.cookCount > 0
        ? ' · 做过 ' + r.cookCount.toString() + ' 次'
        : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 46,
              height: 46,
              child: hasImage
                  ? Image.file(
                      imageFile(r.imagePath!),
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) => _thumbPlaceholder(scheme, r),
                    )
                  : _thumbPlaceholder(scheme, r),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        r.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: appTypeEmphasized(M3ETypeRole.titleSmall),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _kindTag(_kindOf(r), scheme),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  r.minutes.toString() +
                      ' 分钟 · ' +
                      r.servings.toString() +
                      ' 人份 · ' +
                      r.cuisine +
                      done,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // 1.9.73：这行是"这道菜多久、几人份、什么菜系"，挑菜时要读的，
                  // 原来跟 bodySmall（12）走、比菜名（20）小三档；现在 13。
                  style: TextStyle(
                    fontSize: AppType.caption,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 菜名后面挂个「荤 / 素 / 主食」，一眼看出这桌搭没搭对。
  Widget _kindTag(DishKind kind, ColorScheme scheme) {
    final (bg, fg) = switch (kind) {
      DishKind.meat => (scheme.primaryContainer, scheme.onPrimaryContainer),
      DishKind.veg => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      DishKind.staple => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      DishKind.unknown => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        dishKindLabel(kind),
        // 1.9.126：这里原来借用主题的 `labelSmall`（M3 默认 11.0），
        // 和「菜签留给 11.5」的口径差半档。显式落到 [AppType.label]，
        // 顺带让 `ui_1973` 那条 11.5 断言真的在测这枚签，而不是靠底页
        // 「还没拍照片」那行字顺带命中。
        style: TextStyle(
          fontSize: AppType.label,
          height: 1.2,
          fontWeight: FontWeight.w500,
          color: fg,
        ),
      ),
    );
  }

  // 1.9.126：缩略图空位以前是一枚通用的碗图标，三行挑出来全是同一张图，
  // 等于没给识别线索。改成和首页 / 选菜网格同一套首字色卡：菜系色 + 菜名首字。
  // 46 的方块里字号给 22（色卡在 16:9 大图上是 96，按面积折过来差不多）。
  Widget _thumbPlaceholder(ColorScheme scheme, RecipeRow r) => Container(
    color: DishGlyph.fillOf(scheme, r.cuisine),
    alignment: Alignment.center,
    child: ExcludeSemantics(
      child: Text(
        _initialOf(r.name),
        maxLines: 1,
        style: TextStyle(
          fontSize: AppCoverMark.thumb,
          height: 1,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface.withValues(
            alpha: AppCoverMark.thumbAlphaOf(scheme),
          ),
        ),
      ),
    ),
  );

  /// 菜名首字，和 `DishPlaceholderCard._initial`、选菜网格同一取法。
  static String _initialOf(String name) {
    final t = name.trim();
    if (t.isEmpty) return '·';
    return String.fromCharCode(t.runes.first);
  }
}
