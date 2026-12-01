import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';
import '../data/db.dart';
import '../data/image_store.dart';
import 'app_controls.dart';
import 'app_surfaces.dart';
import 'cover_badge.dart';

/// 首页顶部的「今天」卡（1.9 P1）。
///
/// 为什么需要它：一本离线菜谱最容易变成"存了两百道、每天还是不知道吃啥"。
/// 这张卡把「今天做什么」变成一个可执行的东西——一张大图、一句理由、
/// 一个开始按钮，不用先去筛、再去搜。
///
/// 版式照 Crouton / NYT 的做法：**图上叠字**。白字必须配底部渐变压暗，
/// 否则遇到浅色菜（白灼虾、蒸蛋）字会直接消失。
///
/// 1.9.2：撤掉图上那颗「开始做」实底按钮。它把「今天做什么」做成了
/// 一份日程表——只能照着执行；而这张卡真正该干的是"看一眼就点进去"，
/// 想开火在详情页那颗主按钮上做。撤掉后卡面只剩菜名 + 一句理由，
/// 也不再是整屏唯一一个饱和色块。
///
/// 1.9.45：这张卡其实有**两种版式**，取决于有没有封面。有图 → 图上叠字；
/// 没图 → 纸面版（纸底墨字 + 左上「今天做」 + 右下淡相机）。理由见 build() 里
/// 那段注释：白色写死在一个浅底上，只会得到一块"灰蒙蒙的坏图"。
class TodayCard extends StatelessWidget {
  const TodayCard({
    super.key,
    required this.recipe,
    required this.reason,
    required this.onOpen,
    this.onLongPress,
  });

  final RecipeRow recipe;

  /// 一句话理由：「12 天没做了」/「还没做过」/「今天做过」。
  final String reason;
  final VoidCallback onOpen;

  /// 长按：弹「开始做 / 加到采购清单」的菜单。
  ///
  /// 撤掉图上那颗按钮之后，这张卡是首页最大的一块"今天该做这道"的暗示，
  /// 开火入口就该还挂在这儿——只是从常驻按钮挪进长按。
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasImage = hasCoverImage(recipe.imagePath);
    // 1.9.45：没封面的时候不再"灰底 + 白字"。
    //
    // 原来无图走 _placeholder（浅底 + 一个碗），字却仍然写死白色、压在 62% 的
    // 黑色渐变上——浅色主题下整块灰蒙蒙，字也发灰，读起来像一张坏图。
    // 图上叠字这套版式的前提是"有一张图"，没图就该换纸面：纸底、墨字、
    // 左上角一个小标签说明它是"今天做"，右下角一枚淡相机说明"这道菜还差张照片"。
    if (!hasImage) {
      return AppCard(
        clipBehavior: Clip.antiAlias,
        child: AppTappable(
          onTap: onOpen,
          onLongPress: onLongPress,
          semanticLabel: '今天做 ' + recipe.name,
          child: AspectRatio(
            aspectRatio: kCoverAspect,
            child: Container(
              color: scheme.surfaceContainerLow,
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '今天做',
                    style: TextStyle(
                      fontSize: AppType.label,
                      height: 1.2,
                      letterSpacing: 1.2,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              recipe.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: AppType.title,
                                height: 1.2,
                                fontWeight: AppType.titleWeight,
                                letterSpacing: -0.2,
                                color: scheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: AppSpace.xs),
                            Text(
                              reason,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: AppType.caption,
                                height: 1.3,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
                      // 和列表里的清单行同一个记号：这道菜还没拍照片。
                      Icon(
                        Icons.photo_camera_outlined,
                        size: 18,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: AppTappable(
        onTap: onOpen,
        onLongPress: onLongPress,
        semanticLabel: '今天做 ' + recipe.name,
        child: AspectRatio(
          aspectRatio: kCoverAspect,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.file(
                imageFile(recipe.imagePath!),
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) => _placeholder(scheme),
              ),
              // 三段式压暗：0.62 → 0.22 → 0。两段的时候中间会留一道硬边，
              // 白字的底就"断"了，看起来像贴上去的标签。
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0x9E000000), Color(0x38000000), Color(0x00000000)],
                    stops: [0.0, 0.55, 1.0],
                  ),
                ),
              ),
              // 1.9.52：有图的今日卡以前光秃秃一张照片，只有菜名和一句理由——
              // 跟下面那张大图卡长得一模一样，扫下来得读角标/元信息才知道
              // 哪张是"今天做"。现在左上角给一枚墨底「今天做」：
              // 和纸面版左上角那行字同一个词、同一个角，两套皮肤同一个意思；
              // 列表卡的角标在右上角，位置也顺带把两者分开了。
              Positioned(
                top: AppSpace.sm + 2,
                left: AppSpace.sm + 2,
                child: const CoverBadge(text: '今天做', highlight: true),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recipe.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: AppType.title,
                        height: 1.2,
                        fontWeight: AppType.titleWeight,
                        letterSpacing: -0.2,
                        color: Color(0xFFFFFFFF),
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: AppType.caption,
                        height: 1.3,
                        color: Color(0xD9FFFFFF),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder(ColorScheme scheme) => Container(
    color: scheme.surfaceContainerLow,
    alignment: Alignment.center,
    child: Icon(
      Icons.ramen_dining_outlined,
      color: scheme.onSurfaceVariant,
      size: 40,
    ),
  );
}
