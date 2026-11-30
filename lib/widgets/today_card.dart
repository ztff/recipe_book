import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';
import '../core/motion.dart';
import '../data/db.dart';
import '../data/image_store.dart';
import 'app_controls.dart';
import 'app_surfaces.dart';
import 'press_scale.dart';

/// 首页顶部的「今天」卡（1.9 P1）。
///
/// 为什么需要它：一本离线菜谱最容易变成"存了两百道、每天还是不知道吃啥"。
/// 这张卡把「今天做什么」变成一个可执行的东西——一张大图、一句理由、
/// 一个开始按钮，不用先去筛、再去搜。
///
/// 版式照 Crouton / NYT 的做法：**图上叠字**。白字必须配底部渐变压暗，
/// 否则遇到浅色菜（白灼虾、蒸蛋）字会直接消失。
class TodayCard extends StatelessWidget {
  const TodayCard({
    super.key,
    required this.recipe,
    required this.reason,
    required this.onOpen,
    required this.onCook,
  });

  final RecipeRow recipe;

  /// 一句话理由：「12 天没做了」/「还没做过」/「今天做过」。
  final String reason;
  final VoidCallback onOpen;
  final VoidCallback onCook;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasImage = recipe.imagePath != null && recipe.imagePath!.isNotEmpty;
    return AppCard(
      clipBehavior: Clip.antiAlias,
      child: AppTappable(
        onTap: onOpen,
        semanticLabel: '今天做 ' + recipe.name,
        child: AspectRatio(
          aspectRatio: kCoverAspect,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasImage)
                Image.file(
                  imageFile(recipe.imagePath!),
                  fit: BoxFit.cover,
                  errorBuilder: (c, e, s) => _placeholder(scheme),
                )
              else
                _placeholder(scheme),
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
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            reason,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: AppType.caption,
                              height: 1.3,
                              color: Color(0xD9FFFFFF),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.md),
                        _CookButton(onTap: onCook),
                      ],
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

/// 图上唯一的主操作。焦糖实底 + 奶油字，一屏就它一个饱和色块。
class _CookButton extends StatelessWidget {
  const _CookButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PressScale(
      scale: AppMotion.pressScale,
      child: AppTappable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        semanticLabel: '开始烹饪',
        semanticButton: true,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text(
            '开始做',
            style: TextStyle(
              fontSize: 13,
              height: 1.2,
              fontWeight: FontWeight.w600,
              color: scheme.onPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
