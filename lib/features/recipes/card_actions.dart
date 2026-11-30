import '../../platform/material_bridge.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../core/design_tokens.dart';
import '../../data/db.dart';
import '../../widgets/app_surfaces.dart';

/// 长按一张菜谱卡能做的两件事。
///
/// 1.9.3：1.9.2 把今日卡上的「开始做」按钮和卡片左滑都撤了，首页就再没有
/// 一条"直接开火"的路——都得先进详情页。长按本来就是这张卡的第二个入口
/// （1.8.x 起只挂着"加采购清单"），把开火放进来正好：**不占版面，
/// 又让老路径回到一次长按的距离**。
///
/// 为什么是菜单而不是"长按直接进烹饪"：直接进会把"加采购清单"挤掉，
/// 而且长按是没法反悔的——误触就直接跳到全屏烹饪模式里，代价太大。
/// 两行菜单多一次点击，但两只手都不用离开卡片。
enum CardAction { cook, shopping }

/// 弹出长按菜单。返回 null 表示用户没选（点遮罩、按返回）。
Future<CardAction?> showCardActions(
  BuildContext context, {
  required RecipeRow recipe,
}) {
  return M3EBottomSheet.show<CardAction>(
    context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 一行菜名当锚点：卡片被弹层挡住之后，还能确认"点的是哪道菜"。
          // 用 Caption 的灰调而不是标题色——它是说明，不是标题。
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
            child: Text(
              recipe.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppType.caption,
                height: 1.3,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          AppListTile(
            leading: const Icon(Icons.local_fire_department_outlined),
            title: const Text('开始做'),
            onTap: () => Navigator.pop(c, CardAction.cook),
          ),
          AppListTile(
            leading: const Icon(Icons.add_shopping_cart),
            title: const Text('加到采购清单'),
            onTap: () => Navigator.pop(c, CardAction.shopping),
          ),
        ],
      ),
    ),
  );
}
