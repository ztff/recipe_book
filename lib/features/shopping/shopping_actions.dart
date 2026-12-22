import '../../platform/material_bridge.dart';

import '../../core/design_tokens.dart';
import '../../core/servings_scale.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import 'shopping_plan.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_dialogs.dart';
import '../../widgets/app_feedback.dart';

/// 「把这一道菜加到采购清单」——列表长按、详情页按钮共用。
///
/// 先问份量，再问是并进现有清单还是替换掉。菜谱一多，从菜谱那边
/// 顺手加一条比先去采购页再选一道要快。
Future<void> addRecipeToShopping(BuildContext context, RecipeRow recipe) async {
  final choice = await showAppDialog<({int servings, bool append})>(
    context: context,
    builder: (_) => _AddToShoppingDialog(recipe: recipe),
  );
  if (choice == null) return;

  final items = planShopping(
    recipes: [recipe],
    servings: {recipe.id: choice.servings},
    ingredientsOf: appDb.ingredientsOf,
  );
  if (items.isEmpty) {
    _snack(context, '「' + recipe.name + '」还没写用料');
    return;
  }

  final planDishes = [
    (recipeId: recipe.id, name: recipe.name, servings: choice.servings),
  ];

  if (choice.append) {
    final r = appDb.appendShopping(items, dishes: planDishes);
    _snack(
      context,
      '已加入「' + recipe.name + '」：新增 ' +
          r.added.toString() +
          ' 条' +
          (r.merged > 0 ? '，合并 ' + r.merged.toString() + ' 条' : ''),
    );
  } else {
    // 1.9.114：条数按落库之后的算（同名同单位会被并成一行），
    // 否则提示说 11 条、清单上只有 10 行。
    final written = mergeSameName(items);
    final mergedCount = items.length - written.length;
    final kept = appDb.replaceShopping(items, dishes: planDishes);
    _snack(
      context,
      '清单已换成「' + recipe.name + '」：' +
          written.length.toString() +
          ' 条' +
          (mergedCount > 0 ? '，合并 ' + mergedCount.toString() + ' 条' : '') +
          (kept > 0 ? '，保住了 ' + kept.toString() + ' 条已买' : ''),
    );
  }
}

void _snack(BuildContext context, String text) {
  if (!context.mounted) return;
  appSnack(text, context: context);
}

class _AddToShoppingDialog extends StatefulWidget {
  const _AddToShoppingDialog({required this.recipe});

  final RecipeRow recipe;

  @override
  State<_AddToShoppingDialog> createState() => _AddToShoppingDialogState();
}

class _AddToShoppingDialogState extends State<_AddToShoppingDialog> {
  late int _servings =
      widget.recipe.servings.clamp(kMinServings, kMaxServings);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppAlertDialog(
      title: const Text('加到采购清单'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.recipe.name),
          const SizedBox(height: AppSpace.md),
          Row(
            children: [
              Text('按几人份算', style: TextStyle(color: scheme.onSurfaceVariant)),
              const Spacer(),
              AppIconButton(
                tooltip: '少一人份',
                onPressed: _servings > kMinServings
                    ? () => setState(() => _servings--)
                    : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(_servings.toString() + ' 人份',
                  style: Theme.of(context).textTheme.titleSmall),
              AppIconButton(
                tooltip: '多一人份',
                onPressed: _servings < kMaxServings
                    ? () => setState(() => _servings++)
                    : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.noteGap),
          Text(
            '追加：并进现有清单。替换：清掉旧清单只留这一道。',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
      actions: [
        AppTextButton(
          muted: true,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        AppTextButton(
          onPressed: () => Navigator.of(context)
              .pop((servings: _servings, append: false)),
          child: const Text('替换'),
        ),
        AppFilledButton(
          onPressed: () =>
              Navigator.of(context).pop((servings: _servings, append: true)),
          child: const Text('追加'),
        ),
      ],
    );
  }
}
