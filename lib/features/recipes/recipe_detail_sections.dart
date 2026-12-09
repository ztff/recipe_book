import 'package:material_3_expressive/material_3_expressive.dart';

import '../../platform/material_bridge.dart';

import '../../core/constants.dart';
import '../../core/design_tokens.dart';
import '../../core/paths.dart';
import '../../data/image_store.dart';
import '../../widgets/photo_viewer.dart';
import '../../core/servings_scale.dart';
import '../../core/theme.dart';
import '../../data/db.dart';
import '../../widgets/app_controls.dart';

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
  return Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(
        text,
        style: TextStyle(
          fontSize: AppType.title,
          height: 1.2,
          fontWeight: AppType.titleWeight,
          letterSpacing: -0.2,
          color: scheme.onSurface,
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
      if (trailing != null) ...[const Spacer(), trailing],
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
    borderRadius: BorderRadius.circular(24),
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
                  style: TextStyle(
                    fontSize: AppType.body,
                    height: 1.4,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                scaledQtyText(i.qty, i.unit, d.recipe.servings, shownServings),
                style: TextStyle(
                  fontSize: AppType.body,
                  height: 1.4,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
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

List<Widget> stepTiles(BuildContext context, RecipeDetail d) {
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
        // 步骤之间 20：比用料行（12）松一档，读的时候能分清"这一步结束了"。
        padding: const EdgeInsets.only(bottom: 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1.8.90：编号从"焦糖色实心圆"改成"灰数字 + 固定宽度"。
            // 实心圆一屏出现七八个，就成了背景里的色块；编号的作用只是
            // 让人数到第几步，不需要被看见。
            //
            // 1.9.87：编号的行盒必须和正文首行**等高**，否则字小的那个会
            // 顶到上面去（原来两边各写 height: 1.55，11.5 与 15 的行盒差
            // 7px，数字看着像浮在段落上沿）。这里按正文行盒反算倍数，
            // 行盒同高之后基线只差不到 1px。
            SizedBox(
              width: 20,
              child: Text(
                (i + 1).toString(),
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: AppType.caption,
                  height: AppType.body * AppType.stepHeight / AppType.caption,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.4,
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 正文 Body 15 / 1.55；超过 4 行先收起，点"展开"看全。
                  _StepText(text: d.steps[i].text),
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
                          borderRadius: BorderRadius.circular(12),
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
                      padding: const EdgeInsets.only(top: 6),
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
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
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

String fmtDuration(int sec) {
  final m = sec ~/ 60;
  final s = sec % 60;
  return m.toString().padLeft(2, '0') + ':' + s.toString().padLeft(2, '0');
}



/// 一步的正文：默认最多 4 行，超出收成省略号 + 「展开全文」。
///
/// 为什么要收：本地菜谱里"步骤"经常是整段抄下来的（一行一百多字），
/// 详情页一屏就被第一步占满，后面的步骤要滑三屏才看到——违背"实用优先"。
class _StepText extends StatefulWidget {
  const _StepText({required this.text});
  final String text;

  @override
  State<_StepText> createState() => _StepTextState();
}

class _StepTextState extends State<_StepText> {
  static const int _maxLines = 4;

  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontSize: AppType.body,
      height: AppType.stepHeight,
      color: scheme.onSurface,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // 先量一遍：没超过 4 行就不显示「展开」，省掉一个无用的入口。
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: _maxLines,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: constraints.maxWidth);
        final clipped = painter.didExceedMaxLines;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: style,
              maxLines: _open ? null : _maxLines,
              overflow: _open ? null : TextOverflow.ellipsis,
            ),
            if (clipped || _open)
              Padding(
                // 1.9.87：6 → 8。行盒从 23.25 抬到 24（15×1.62 取整）之后，6 看着贴着
                // 最后一行；8 才和行距同一个呼吸。
                padding: const EdgeInsets.only(top: 8),
                // 1.9.100：原来是个裸 GestureDetector，点「展开全文」完全没有回执
                // —— 这恰恰是一个会被反复点的动作。换 AppTappable：按下有一块
                // 贴字的高亮，读屏也能报出"按钮"。
                child: AppTappable(
                  onTap: () => setState(() => _open = !_open),
                  borderRadius: BorderRadius.circular(4),
                  semanticLabel: _open ? '收起全文' : '展开全文',
                  semanticButton: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                    child: Text(
                      _open ? '收起' : '展开全文',
                      style: TextStyle(
                        fontSize: AppType.label,
                        height: 1.2,
                        letterSpacing: 0.6,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

