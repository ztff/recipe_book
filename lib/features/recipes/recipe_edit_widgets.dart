import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../platform/material_bridge.dart';

import '../../core/design_tokens.dart';
import '../../core/diag.dart';
import '../../core/motion.dart';
import '../../core/recipe_type.dart';
import '../../core/theme.dart';
import '../../data/image_store.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_fields.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/press_scale.dart';

/// 编辑页的「用料行」与「步骤卡」。
///
/// 1.7.52 从 `recipe_edit_page.dart`（1608 行）拆出来：这个文件只放
/// 「给定一份数据，画成什么样」，页面那边只管状态和业务流程。
/// 拆的时候刻意把三个对话回调做成参数（选分组 / 选单位 / 选计时），
/// 页面里剩下的那层薄包装负责弹窗、setState、改列表——
/// 这样这里完全不认识 `_ings` / `_steps`，改版式不会牵动保存逻辑。

/// 一行用料：分组签 + 名称 + 数量 + 单位 + 删除。
class IngEdit {
  IngEdit({
    String name = '',
    String qty = '',
    this.grp = '主料',
    this.unit = '克',
    this.low = false,
  }) : nameCtrl = TextEditingController(text: name),
       qtyCtrl = TextEditingController(text: qty);

  final TextEditingController nameCtrl;
  final TextEditingController qtyCtrl;
  String grp;
  String unit;

  /// 识别置信度偏低，卡片上会标出来提醒核对。
  bool low;

  void dispose() {
    nameCtrl.dispose();
    qtyCtrl.dispose();
  }
}

/// 一步做法：文字 + 计时 + 配图。
class StepEdit {
  StepEdit({
    String text = '',
    this.timerSeconds,
    this.imagePath,
    this.low = false,
  }) : textCtrl = TextEditingController(text: text);

  final TextEditingController textCtrl;
  int? timerSeconds;
  String? imagePath;
  bool low;

  void dispose() => textCtrl.dispose();
}

/// 计时预设。null = 不用计时。
const List<int?> timerPresets = [null, 60, 180, 300, 600, 1800];

bool isCustomTimer(int? sec) => sec != null && !timerPresets.contains(sec);

String timerLabel(int sec) {
  if (sec % 60 != 0) return sec.toString() + ' 秒';
  final m = sec ~/ 60;
  if (m < 60) return m.toString() + ' 分钟';
  final h = sec ~/ 3600;
  final rest = (sec % 3600) ~/ 60;
  return rest == 0
      ? h.toString() + ' 小时'
      : h.toString() + ' 小时 ' + rest.toString() + ' 分';
}

/// 识别置信度偏低时的小标，点一下收掉。
///
/// 1.9.100：颜色改走 [warnAccent]（深色下换一档更亮的橙）；这里没有
/// `context` 参数，包一层 `Builder` 就地取，调用点不用动。
Widget lowConfidenceMark(VoidCallback onDismiss) => Builder(
  builder: (context) {
    final accent = warnAccent(Theme.of(context).brightness);
    return M3ETooltip(
      message: '这行的字识别得没把握，核对一下',
      child: AppTappable(
        onTap: onDismiss,
        // 1.9.127：写死的 10 收进控件档。
        borderRadius: BorderRadius.circular(AppRadius.control),
        semanticLabel: '这行识别没把握',
        semanticButton: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Icon(Icons.error_outline, size: 16, color: accent),
        ),
      ),
    );
  },
);

class IngredientEditRow extends StatelessWidget {
  const IngredientEditRow({
    super.key,
    required this.value,
    required this.onPickGroup,
    required this.onPickUnit,
    required this.onRemove,
    required this.onClearLow,
  });

  final IngEdit value;
  final VoidCallback onPickGroup;
  final VoidCallback onPickUnit;
  final VoidCallback onRemove;
  final VoidCallback onClearLow;

  @override
  Widget build(BuildContext context) {
    final e = value;
    final scheme = Theme.of(context).colorScheme;

    // 1.8.6：字号一大，这一行就塞不下了。分组签、数量、单位都是「内容多长
    // 就多宽」的东西，135% 下光它们三个就把宽度吃光，名称只剩 60dp，
    // 数量框的「数量」两字被裁掉——看起来像个坏掉的空槽（实拍确认）。
    // 大字号下改成两行：第一行分组签 + 名称 + 删除，第二行数量 + 单位。
    final double scale = MediaQuery.textScalerOf(context).scale(1.0);
    final bool stacked = scale >= 1.2;

    // 1.9.100：分组签原来是裸 GestureDetector，按下去毫无回执（一行里
    // 唯一"能点但没有反应"的东西）。换成 AppTappable + PressScale，
    // 和旁边的胶囊、按钮同一套手感。
    final Widget tag = PressScale(
      scale: AppMotion.chipPressScale,
      child: AppTappable(
        onTap: onPickGroup,
        borderRadius: BorderRadius.circular(AppRadius.small),
        semanticLabel: '用料分组：' + e.grp,
        semanticButton: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          child: Text(
            e.grp,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: scheme.onSecondaryContainer),
          ),
        ),
      ),
    );

    // 1.9.133：与浏览页用料行共用同一常量 RecipeType.ingredient（15 / 1.4 / 字距 0）。
    const ingredientTextStyle = RecipeType.ingredient;

    final Widget nameField = AppTextField(
      controller: e.nameCtrl,
      hint: '名称',
      // 识别没把握：整块换成淡橙底。原来是一圈 Material 的橙线，
      // 换 M3E 后没有逐点边框，用底色表达同一件事。
      // 1.9.100：底色改走 warnTint，深色下换更亮的一档。
      tint: e.low ? warnTint(Theme.of(context).brightness) : null,
      textStyle: ingredientTextStyle,
    );

    final Widget qtyField = SizedBox(
      // 1.9.127 A8：两个宽度都是"放得下三位数 + 两侧 16"的下限，不是随手写。
      // 堆叠档（135% 及以上）跟 unit 一起占满第二行，96 能装「1000」；
      // 单行档（字号 100–119%）只有 58，因为名称要 flex 4 吃剩下的宽度。
      width: stacked ? 96 : 58,
      child: AppTextField(
        controller: e.qtyCtrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        hint: '数量',
        textStyle: ingredientTextStyle,
      ),
    );

    final Widget unitField = AppTappable(
      borderRadius: BorderRadius.circular(AppRadius.field),
      onTap: onPickUnit,
      child: Container(
        height: appFieldHeight(context),
        alignment: Alignment.centerLeft,
        // 1.9.127 A8：横向内边 12 → 16，跟 M3E 输入框对齐。
        // 这一行三个槽原来的文字左起点是三个数：分组签 8（chip 的脚垫）、
        // 名称与数量 16（`M3ETextFieldTheme.horizontalPadding` 的默认，我们
        // 没有覆盖它）、单位 12（这里手写的）。三个数字并排在同一行里，
        // 135% 下「200」「克」两个字跟上面的「细面条」差 4dp，读起来像
        // 单位盒窄了一截（`a8-edit-ing.png`）。
        // 改成 16 是让这一行的**输入类槽**统一：名称、数量、单位三块都是
        // "填什么"的槽，等价就要同内边。分组签不跟——它是 chip，不是槽，
        // 8 是 chip 的标准脚垫，改 16 会让「调料」两字把整行吃掉。
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
        // 1.9.124（批二 U07，同日修正）：用料单位框跟着输入框一起回
        // surfaceContainerHighest（M3 filled 的容器档）。之前写的
        // surfaceContainerLowest 是六档最低，深色下比纸面还暗。
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadius.field),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.9),
          ),
        ),
        child: Text(
          e.unit.isEmpty ? '无' : e.unit,
          overflow: TextOverflow.ellipsis,
          // 1.9.132（A）：原来继承 bodyMedium（14/20/0.25），跟旁边输入框的 15 对不上。
          style: ingredientTextStyle.copyWith(color: scheme.onSurface),
        ),
      ),
    );

    final Widget removeBtn = AppIconButton(
      onPressed: onRemove,
      icon: const Icon(Icons.remove_circle_outline, size: 20),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (e.low) lowConfidenceMark(onClearLow),
                    tag,
                    const SizedBox(width: AppSpace.pair),
                    Expanded(child: nameField),
                    removeBtn,
                  ],
                ),
                const SizedBox(height: AppSpace.pair),
                Row(
                  children: [
                    qtyField,
                    const SizedBox(width: AppSpace.pair),
                    // 不定宽拉伸的话，「克」会孤零零吊在一个超宽框的左边。
                    // 1.9.127 A8：堆叠档给 150——「毫升」这类两字单位 + 16 内边
                    // 还有余量，长单位名（「汤匙」）也放得下；单行档只有 86，
                    // 因为同一行里还有名称和数量。
                    SizedBox(width: 150, child: unitField),
                  ],
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (e.low) lowConfidenceMark(onClearLow),
                tag,
                const SizedBox(width: AppSpace.pair),
                Expanded(flex: 4, child: nameField),
                const SizedBox(width: AppSpace.pair),
                qtyField,
                const SizedBox(width: AppSpace.pair),
                SizedBox(width: 86, child: unitField),
                removeBtn,
              ],
            ),
    );
  }
}

class StepEditCard extends StatelessWidget {
  const StepEditCard({
    super.key,
    required this.index,
    required this.value,
    required this.onPickImage,
    required this.onEditImage,
    required this.onClearImage,
    required this.onTimerSelected,
    required this.onCustomTimer,
    required this.onRemove,
    required this.onClearLow,
  });

  final int index;
  final StepEdit value;
  final VoidCallback onPickImage;
  /// 1.9.132：点已有配图本身——弹「调整这张图 / 换一张 / 移除图片」。
  final VoidCallback onEditImage;
  final VoidCallback onClearImage;

  /// null = 不用计时；[timerPresets] 里的是预设。
  final ValueChanged<int?> onTimerSelected;

  /// 点「自定义」：交给页面弹时长对话框。
  final VoidCallback onCustomTimer;
  final VoidCallback onRemove;
  final VoidCallback onClearLow;

  @override
  Widget build(BuildContext context) {
    final s = value;
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: scheme.surfaceContainerLow,
      // 1.9.127（A4 乙）：左 12 → 卡片内边 16；右仍 8。
      //
      // 左边必须跟其他卡齐：这一档步骤卡直接铺满编辑页宽度，左 12 加上页面
      // 那圈 20，内容落在 32，比上方菜名卡（36）少 4 —— 在编辑页里往下扫，
      // 序号圆是唯一往左探出去的一列。
      //
      // 右边留 8 是有意的：里面是「拖动柄」+「删这一步」两颗图标按钮，各自
      // 已有 8 的内边，视觉上到卡边约 16；硬加到 16 会把这两颗推离右缘，
      // 中间的输入框再窄 8dp，135% 下多折一行不值。
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.card, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    (index + 1).toString(),
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: scheme.onPrimaryContainer),
                  ),
                ),
                if (s.low) ...[
                  const SizedBox(width: AppSpace.pair),
                  lowConfidenceMark(onClearLow),
                ],
                const Spacer(),
                ReorderableDragStartListener(
                  index: index,
                  child: const M3ETooltip(
                    message: '按住拖动排序',
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Icon(Icons.drag_handle, size: 18),
                    ),
                  ),
                ),
                AppIconButton(
                  onPressed: onRemove,
                  icon: const Icon(Icons.remove_circle_outline, size: 18),
                ),
              ],
            ),
            AppTextField(
              controller: s.textCtrl,
              maxLines: null,
              minLines: 2,
              hint: '这一步做什么…',
              // 直接写在卡片上，不要输入框自己的底色和圆角。
              borderless: true,
              // 1.9.133：与浏览页步骤正文共用 RecipeType.step（15 / 1.62 / 字距 0）。
              textStyle: RecipeType.step,
              // 1.9.135：内容宽度对齐详情页步骤正文。
              // 详情页正文宽 = 屏宽 − 页边 20×2 − 编号列 20 − 间距 12 = 屏宽 − 72。
              // 编辑页：屏宽 − 页边 20×2 = 卡片宽；卡片内边距横 16+8 = 24，
              // M3E 输入框自身再各让 h 并含 1dp 内描边 → 宽 = 屏宽 − 64 − 2h − 2。
              // 令两者相等：h = 3。
              horizontalPadding: 3,

            ),
            if (s.imagePath != null)
              Stack(
                children: [
                  // 1.9.132：点配图本身就能改这张（以前只有右上角 × 能点、
                  // 换图得去下面那枚按钮）。
                  AppTappable(
                    onTap: onEditImage,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    semanticLabel: '调整这一步的配图',
                    semanticButton: true,
                    child: ClipRRect(
                      // 1.9.127：写死的 10 收进控件档。
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      child: Image.file(
                        imageFile(s.imagePath!),
                        width: double.infinity,
                        height: 140,
                        fit: BoxFit.cover,
                        errorBuilder: (_, e, __) {
                          diag('edit.stepImgErr ' + e.toString());
                          return const SizedBox.shrink();
                        },
                      ),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: 0.85),
                        shape: BoxShape.circle,
                      ),
                      child: AppIconButton(
                        dense: true,
                        icon: const Icon(Icons.close, size: 16),
                        tooltip: '去掉这一步的配图',
                        onPressed: onClearImage,
                      ),
                    ),
                  ),
                ],
              ),
            Row(
              children: [
                AppTextButton.icon(
                  onPressed: onPickImage,
                  icon: const Icon(Icons.image_outlined, size: 16),
                  label: Text(s.imagePath == null ? '配图' : '换图'),
                ),
                const Spacer(),
              ],
            ),
            Wrap(
              spacing: AppSpace.pair,
              children: [
                for (final opt in timerPresets)
                  AppChoiceChip(
                    label: Text(opt == null ? '不用计时' : timerLabel(opt)),
                    selected: s.timerSeconds == opt,
                    onSelected: (_) => onTimerSelected(opt),
                  ),
                AppChoiceChip(
                  label: Text(
                    isCustomTimer(s.timerSeconds)
                        ? timerLabel(s.timerSeconds!) + ' 自定义'
                        : '自定义',
                  ),
                  selected: isCustomTimer(s.timerSeconds),
                  onSelected: (_) => onCustomTimer(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 编辑页的一行分区头：小图标 + 标题 + 右侧一两个文字动作（1.9.64）。
///
/// 原来「食材」「步骤」两处各写了一遍几乎一样的 `Row`，图标和动作都取
/// `scheme.primary`。一屏里「食材」图标、「整理」、「加一行」，再往下还有
/// 「步骤」图标和「加一步」——橙色文字已经五处，而顶栏那个真正要按的
/// 「保存」反而找不着（实拍确认，字号 135%）。
///
/// 现在三档分开：图标降成灰（它只是给标题配个记号，不是内容也不是动作），
/// 文字动作改墨色（能点，但不是这一屏的主角），焦糖留给顶栏唯一的「保存」。
/// 也顺手把两处重复收成一个组件，免得下次只改了一边。
class EditSectionHeader extends StatelessWidget {
  const EditSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.actions = const [],
  });

  final IconData icon;
  final String title;
  final List<EditSectionAction> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        const SizedBox(width: AppSpace.pair),
        // 1.9.133：分区头字号对齐浏览页「食材」「步骤」（20 / 1.2 / w600）。
        Text(
          title,
          style: RecipeType.sectionTitle.copyWith(color: scheme.onSurface),
        ),
        const Spacer(),
        for (final a in actions)
          AppTextButton.icon(
            onPressed: a.onPressed,
            icon: Icon(a.icon, size: 18),
            label: Text(a.label),
            // 显式传色：不传就退回主题焦糖，等于白改。
            color: scheme.onSurface,
          ),
      ],
    );
  }
}

/// 分区头右侧的一个文字动作。
class EditSectionAction {
  const EditSectionAction(this.icon, this.label, this.onPressed);

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
}
