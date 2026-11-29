import 'package:material_3_expressive/material_3_expressive.dart';

import '../../platform/material_bridge.dart';

import '../../core/constants.dart';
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
      AppIconButton(
        dense: true,
        onPressed: cur > kMinServings ? onMinus : null,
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
          onPressed: onReset,
          icon: const Icon(Icons.restart_alt),
          tooltip: '回到原始份量',
        ),
      AppIconButton(
        dense: true,
        onPressed: cur < kMaxServings ? onPlus : null,
        icon: const Icon(Icons.add_circle_outline),
        tooltip: '增加份量',
      ),
    ],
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
                scaledQtyText(i.qty, i.unit, d.recipe.servings, shownServings),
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
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: scheme.onPrimaryContainer),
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
                            fmtDuration(d.steps[i].timerSeconds!),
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
