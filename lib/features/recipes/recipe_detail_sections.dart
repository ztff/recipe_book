import 'package:material_3_expressive/material_3_expressive.dart';

import '../../platform/material_bridge.dart';

import '../../core/constants.dart';
import '../../core/design_tokens.dart';
import '../../core/paths.dart';
import '../../data/image_store.dart';
import '../../widgets/photo_viewer.dart';
import '../../core/servings_scale.dart';
import '../../core/recipe_type.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/step_body_text.dart';
import '../../widgets/step_swipe_toggle.dart';

/// 详情页里的几块内容：小节标题、份量调节、食材分组、步骤、做过的记录。
///
/// 1.7.52 从 `recipe_detail_page.dart`（746 行）拆出来。这些函数只吃
/// `RecipeDetail` + 几个回调，不认识页面的 state，所以能真正搬走；
/// 份量加减原来直接改 `_servingsOverride`，现在换成三个回调交给页面。
Widget detailSectionTitle(
  BuildContext context,
  String text, {
  IconData? icon,
  Widget? trailing,
  String? hint,
}) {
  final scheme = Theme.of(context).colorScheme;
  // 1.8.90：去掉小节标题的焦糖图标。详情页一屏同时出现三个小节标题，
  // 三个橙色小图标就等于三处强调色，直接顶掉"一屏最多两处"的配额；
  // 标题靠字号（20）和字重（600）自己就立得住。
  // 1.9.127 A3 批二：标题这一组包进 Expanded，标题本身可缩。
  // 页边距从 16 收到 20 之后，320 宽 / 135% 下「食材 + 份量步进器」这一行
  // 溢出 2.0px（`ui_stress_test` 的「详情不溢出」抓住）。原来标题是定宽文本、
  // 中间靠 `Spacer` 顶开，空间不够就只能溢出。
  return Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Expanded(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                // 1.9.133：与编辑页分区头共用 RecipeType.sectionTitle。
                style: RecipeType.sectionTitle.copyWith(color: scheme.onSurface),
              ),
            ),
            if (hint != null) ...[
              const SizedBox(width: 8),
              Text(
                hint,
                style: TextStyle(
                  fontSize: AppType.label,
                  height: 1.2,
                  letterSpacing: 0.6,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
      ?trailing,
    ],
  );
}

/// 食材标题右侧的份量调节。减到原始份量时把覆盖值清掉。
Widget servingsStepper(
  BuildContext context, {
  required int shownServings,
  required int base,
  required VoidCallback onMinus,
  required VoidCallback onPlus,
  required VoidCallback onReset,
}) {
  final scheme = Theme.of(context).colorScheme;
  final cur = shownServings;
  final changed = cur != base;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _stepperHit(
        context,
        icon: Icons.remove_circle_outline,
        tooltip: '减少份量',
        onTap: cur > kMinServings ? onMinus : null,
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
        _stepperHit(
          context,
          icon: Icons.restart_alt,
          tooltip: '回到原始份量',
          onTap: onReset,
        ),
      _stepperHit(
        context,
        icon: Icons.add_circle_outline,
        tooltip: '增加份量',
        onTap: cur < kMaxServings ? onPlus : null,
      ),
    ],
  );
}

/// 份量 ± 的一个点：48×48 的点击区，图标仍是 20。
///
/// 1.9.71：原来用 `AppIconButton(dense: true)`——M3E 的 xs 视觉 32 同时就是
/// 点击区，低于 48dp 的触控地板；而 `inflateHitTarget` 只放大外层 SizedBox，
/// 真正接点击的 `IconButton` 还是 32（1.9.70 量过，见 `docs/ui-framework.md`
/// §7.19）。所以这里不走 M3E，自己搭一层：AppTappable 出 48 的点按区与按压
/// 反馈，居中放一个 20 的图标，视觉和原来一模一样。
Widget _stepperHit(
  BuildContext context, {
  required IconData icon,
  required String tooltip,
  VoidCallback? onTap,
}) {
  final scheme = Theme.of(context).colorScheme;
  return AppTappable(
    onTap: onTap,
    // 1.9.127：24 是 48 方块的一半，不是"第五档圆角"；按语义写成胶囊。
    borderRadius: BorderRadius.circular(AppRadius.pill),
    semanticLabel: tooltip,
    semanticButton: true,
    child: SizedBox(
      width: 48,
      height: 48,
      child: Icon(
        icon,
        size: 20,
        color: onTap == null
            ? scheme.onSurface.withValues(alpha: 0.38)
            : scheme.onSurfaceVariant,
      ),
    ),
  );
}

List<Widget> ingredientGroups(
  BuildContext context,
  RecipeDetail d,
  int shownServings,
) {
  final widgets = <Widget>[];
  for (final g in kIngredientGroups) {
    final items = d.ingredients.where((i) => i.grp == g).toList();
    if (items.isEmpty) continue;
    widgets.add(
      Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(
          g,
          // 1.8.90：分组名从焦糖色小标题改成灰字 Label。分组是"结构"不是
          // "重点"——上色之后一屏出现三个橙色小标题，直接和主按钮抢注意力。
          style: TextStyle(
            fontSize: AppType.label,
            height: 1.2,
            fontWeight: FontWeight.w500,
            letterSpacing: 1.2,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
    for (final i in items) {
      widgets.add(
        Padding(
          // 行距 12（上下各 6），不用分割线——分隔线是表格的语法，
          // 菜谱的用料要读成"一段话"。
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  i.name,
                  // 1.9.133：与编辑页用料输入框同一组字阶（含字距 0，不再继承 0.25）。
                  style: RecipeType.ingredient.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              // 1.9.127 A8：名称与用量之间走 md（这里原来是裸 12）。
              // 详情页这行只有两段，中间这道缝比编辑页四段之间的 pair 宽一档，
              // 因为用量是一整串数字（「200 克」），贴太近会跟菜名连读成一句。
              const SizedBox(width: AppSpace.md),
              Text(
                scaledQtyText(i.qty, i.unit, d.recipe.servings, shownServings),
                // 1.9.133：用量与名称同色（编辑页数量框也是输入色），
                // 不再一半亮一半灰；等宽数字保留做对位。
                style: RecipeType.ingredient.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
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

List<Widget> stepTiles(
  BuildContext context,
  RecipeDetail d, {
  Set<int> done = const <int>{},
  ValueChanged<int>? onToggle,
}) {
  if (d.steps.isEmpty) {
    return [
      Text(
        '还没有步骤',
        style: TextStyle(color: Theme.of(context).colorScheme.outline),
      ),
    ];
  }
  final scheme = Theme.of(context).colorScheme;
  // 编号列与正文首行等高（见下方注释），打勾态的对勾也放在同一个盒里。
  final double lineBox = AppType.body * AppType.stepHeight;
  return [
    for (var i = 0; i < d.steps.length; i++)
      Padding(
        // 步骤之间 20：比用料行（12）松一档，读的时候能分清"这一步结束了"。
        padding: const EdgeInsets.only(bottom: 20),
        child: Builder(
          builder: (context) {
            final isDone = done.contains(i);
            // 1.8.90：编号从"焦糖色实心圆"改成"灰数字 + 固定宽度"。
            // 1.9.87：编号的行盒必须和正文首行**等高**，否则字小的那个会
            // 顶到上面去。1.9.133：做饭时点过的步骤改显对勾。
            final numberBox = SizedBox(
              width: 20,
              height: lineBox,
              child: Align(
                alignment: Alignment.centerRight,
                child: isDone
                    ? Icon(
                        Icons.check_circle,
                        size: 16,
                        color: scheme.primary,
                      )
                    : Text(
                        (i + 1).toString(),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: AppType.caption,
                          height: lineBox / AppType.caption,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.4,
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
              ),
            );
            // 步骤正文与编辑页步骤输入框共用 RecipeType.step（15 / 1.62 / 字距 0），
            // 全文直接展开，不再收成 4 行。打过勾的降为次级色。
            // 1.9.135：原文空白与换行原样保留（不再压空格），行尾
            // 「正文 + 长空格 + 【标签】」由 StepBodyText 按原版意图排版。
            final stepText = StepBodyText(
              d.steps[i].text,
              style: RecipeType.step.copyWith(
                color: isDone
                    ? scheme.onSurfaceVariant.withValues(alpha: 0.6)
                    : scheme.onSurface,
              ),
            );
            // 1.9.133：做饭时能打勾，跟丢步骤时一眼看到做到哪。
            // 1.9.137：放弃点按，改成整行左滑「打勾 / 再左滑取消」——
            // 1.9.136 把点按区缩到编号 + 正文后真机上能点的地方太小；
            // 左滑覆盖整步（含配图），配图自己的点按只负责放大，两者互不抢。
            final head = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                numberBox,
                // 1.9.127 A8：步骤编号与正文之间走 md（原来是裸 12）。
                const SizedBox(width: AppSpace.md),
                Expanded(child: stepText),
              ],
            );
            final tile = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                head,
                // 配图与计时行仍缩进到正文左缘（编号列 20 + 间距 md）。
                if (d.steps[i].imagePath != null)
                  Padding(
                    padding: const EdgeInsets.only(
                      top: 8,
                      left: 20 + AppSpace.md,
                    ),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => showPhotoViewer(
                        context,
                        imageFullPath(d.steps[i].imagePath!),
                        caption: '第 ' + (i + 1).toString() + ' 步',
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.control),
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
                    padding: const EdgeInsets.only(
                      top: 6,
                      left: 20 + AppSpace.md,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 14,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          fmtDuration(d.steps[i].timerSeconds!),
                          style: TextStyle(
                            fontSize: AppType.label,
                            height: 1.2,
                            letterSpacing: 0.6,
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
            if (onToggle == null) return tile;
            return StepSwipeToggle(
              done: isDone,
              onToggle: () => onToggle(i),
              child: tile,
            );
          },
        ),
      ),
  ];
}

Widget cookLogTile(BuildContext context, CookLogRow log) {
  final rating = log.rating ?? 0;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Text(
          log.cookedAt.toLocal().toString().substring(0, 16),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(width: AppSpace.pair),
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

String fmtDuration(int sec) {
  final m = sec ~/ 60;
  final s = sec % 60;
  return m.toString().padLeft(2, '0') + ':' + s.toString().padLeft(2, '0');
}
