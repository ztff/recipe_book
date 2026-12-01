import '../platform/material_bridge.dart';

import '../core/design_tokens.dart';

/// 压在封面上的角标（1.9.45 起是列表卡右上角的那枚胶囊，1.9.52 起今日卡也用）。
///
/// 和清单行里的那种小标签不是一回事：
/// - 清单行的小标签贴在纸面上，可以无底、可以只描边；
/// - 角标压在照片上，照片可能是白灼虾的浅盘，也可能是红烧肉的黑锅，
///   所以必须有**自己的底**：强调的走墨色实底 + 纸白字，普通的走纸底 + 墨字。
///   只靠描边的话，遇到深色照片边就没了。
///
/// 位置由调用方给（[Positioned]），这里只管长相：
/// - 列表卡：右上角，说的是"做过几次 / 几分钟"；
/// - 今日卡：左上角，说的是"今天做"——同一套样子，不同角，扫一眼就知道是两回事。
class CoverBadge extends StatelessWidget {
  const CoverBadge({super.key, required this.text, this.highlight = false});

  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        // 墨底不做到 100% 实：留一点透，照片的固有色从角标里透出来，
        // 就不会像贴在图上的一块贴纸。
        color: highlight
            ? scheme.onSurface.withValues(alpha: 0.88)
            : scheme.surface.withValues(alpha: 0.94),
        border: highlight
            ? null
            : Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.8),
                width: 1,
              ),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        text,
        style: TextStyle(
          color: highlight ? scheme.surface : scheme.onSurfaceVariant,
          fontSize: AppType.label,
          height: 1.2,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
