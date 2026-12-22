import 'dart:io';

import '../../platform/material_bridge.dart';

import '../../core/design_tokens.dart';
import '../../data/image_store.dart';
import 'step_crop_page.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_surfaces.dart';
import '../../widgets/app_bars.dart';

/// 识别完成后让用户过一眼自动截的配图，不满意的可以重新框。
///
/// 自动检测只是「在这一步的区域里找最大空白块」，经常框到跨步骤的图或者
/// 空白处。全部逐张手动框太累，所以先跑自动，这里只给机会改。
class StepCropReviewPage extends StatefulWidget {
  const StepCropReviewPage({
    super.key,
    required this.source,
    required this.imageWidth,
    required this.imageHeight,
    required this.texts,
    required this.rects,
    required this.crops,
    required this.onRecrop,
    this.coverBox,
    this.coverRect,
    this.onCoverChanged,
    this.onPickStepImage,
    this.onPickCover,
  });

  final File source;
  final double imageWidth;
  final double imageHeight;
  final List<String> texts;
  final List<Rect?> rects;

  /// 已经裁好的文件名，和 [rects] 一一对应，null 表示这一步没有图。
  final List<String?> crops;

  /// 按新框重裁一张，返回文件名；返回 null 表示这张不要了。
  /// index 传 -1 表示裁的是封面。
  final Future<String?> Function(Rect rect, int index) onRecrop;

  /// 封面文件名，单元素容器。用户在这里调整后由调用方读走。
  final List<String?>? coverBox;

  /// 封面自动检测出来的位置。
  final Rect? coverRect;

  /// 封面被换掉/去掉之后通知调用方（编辑页据此更新封面卡片）。
  final ValueChanged<String?>? onCoverChanged;

  /// 从相册另选一张照片当某一步的配图，返回存好的文件名（1.9.94）。
  ///
  /// 和 [onRecrop] 的区别是：那个在这张长截图里重新框一块，这个换一张图。
  /// 长截图里本来就没有某一步的图时（纯文字食谱、只截了封面），框十次也框
  /// 不出来——以前这页只有「框选」，等于承诺了一个做不到的动作。
  final Future<String?> Function()? onPickStepImage;

  /// 封面也换一张（1.9.95），返回同上：null 取消、空串不要、其它是文件名。
  ///
  /// 实现方要走 `pickAndCropCover`——封面在列表卡里是 16:9 的一条，整张照片
  /// 塞进去会被裁得莫名其妙，必须让用户自己框。
  final Future<String?> Function()? onPickCover;

  @override
  State<StepCropReviewPage> createState() => _StepCropReviewPageState();
}

class _StepCropReviewPageState extends State<StepCropReviewPage> {
  late List<String?> _crops;
  late List<Rect?> _rects;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _crops = List<String?>.from(widget.crops);
    _rects = List<Rect?>.from(widget.rects);
  }

  Future<void> _adjust(int i) async {
    if (_busy) return;
    final r = await Navigator.of(context).push<Rect?>(
      MaterialPageRoute(
        builder: (_) => StepCropPage(
          source: widget.source,
          imageWidth: widget.imageWidth,
          imageHeight: widget.imageHeight,
          initial: _rects[i],
          stepIndex: i,
          stepText: widget.texts[i],
        ),
      ),
    );
    if (!mounted) return;
    // null 表示用户按了返回键，什么都没决定——别把已有的图当「不要」删掉
    if (r == null) return;
    setState(() => _busy = true);
    try {
      if (r == Rect.zero) {
        // 用户明确点了「不要这张」：清掉已裁的文件
        final old = _crops[i];
        setState(() {
          _crops[i] = null;
          _rects[i] = null;
        });
        if (old != null) {
          deleteImage(old);
        }
      } else {
        final old = _crops[i];
        final name = await widget.onRecrop(r, i);
        if (!mounted) return;
        setState(() {
          _crops[i] = name;
          _rects[i] = r;
        });
        // 重裁成功才删旧的，失败时还能用原来的
        if (name != null && old != null && old != name) {
          deleteImage(old);
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 从相册另选一张照片，直接当这一步的配图（1.9.94）。
  ///
  /// 不做裁切：用户补的就是他想放的那张，再让他框一遍是加戏。存图交给调用方
  /// （`pickAndStoreImage(forStep: true)`，等比缩到 kStepMaxSide 的 JPEG）。
  Future<void> _pickStep(int i) async {
    final pick = widget.onPickStepImage;
    if (pick == null || _busy) return;
    setState(() => _busy = true);
    try {
      final name = await pick();
      if (!mounted || name == null) return;
      final old = _crops[i];
      setState(() {
        _crops[i] = name;
        // 新图不是从这张长截图里框出来的，旧框对它没有意义
        _rects[i] = null;
      });
      if (old != null && old != name) deleteImage(old);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 封面换一张（1.9.95）。
  ///
  /// 回调里已经做完「选图 → 16:9 裁 → 存 JPEG」，这里只负责落位：
  /// null 表示取消，空串表示用户在裁切页点了「不要这张」。
  Future<void> _pickCover() async {
    final pick = widget.onPickCover;
    final box = widget.coverBox;
    if (pick == null || box == null || _busy) return;
    setState(() => _busy = true);
    try {
      final name = await pick();
      if (!mounted || name == null) return;
      final old = box[0];
      final next = name.isEmpty ? null : name;
      setState(() => box[0] = next);
      widget.onCoverChanged?.call(next);
      if (old != null && old != next) deleteImage(old);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 封面那一行。放在最前面，因为它通常就是长截图最上面的成品大图。
  Widget _coverCard(ColorScheme scheme) {
    final box = widget.coverBox;
    final name = box == null ? null : box[0];
    return AppCard(
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.small),
              child: SizedBox(
                width: 84,
                height: 84,
                child: name == null
                    ? ColoredBox(
                        color: scheme.surfaceContainerHighest,
                        child: Center(
                          child: Text(
                            '无图',
                            style: TextStyle(
                              fontSize: AppType.label,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    : Image.file(
                        imageFile(name),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => ColoredBox(
                          color: scheme.surfaceContainerHighest,
                          child: Center(
                            child: Text(
                              '读不到',
                              style: TextStyle(
                                fontSize: AppType.label,
                                color: scheme.error,
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1.9.90：这页一屏能同时出现「封面」「第 N 步」两列标签、
                  // 一列「调整」和右上「完成」，全都焦糖时"要你按的那一个"就没了。
                  // 标签退回次级墨；焦糖只留给「完成」。
                  Text(
                    '封面',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpace.noteGap),
                  // 1.9.82：这行从 12 号升到 13 号以后，34 个字在 135% 下要 4 行，
                  // 而 `maxLines: 3` 把它截成「…再选「不要…」。旁边就是 84 的
                  // 缩略图和「调整」，可用宽度只放得下 26 个字，这里收短到 26。
                  Text(
                    '一般是长截图最上面那张成品图。不要就点「调整」删掉。',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppType.caption,
                      height: 1.4,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 1.9.95：封面和步骤卡对齐——原图里没有成品图时，「框选」框不出来，
            // 得能换一张。封面不能像步骤图那样整张塞进去（列表卡是 16:9），
            // 走的是 pickAndCropCover：选图 → 缩到 1400 → 16:9 框 → 存 JPEG。
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppTextButton(
                  onPressed: _busy ? null : _adjustCover,
                  color: scheme.onSurface,
                  child: Text(name == null ? '框选' : '调整'),
                ),
                if (name == null && widget.onPickCover != null)
                  AppTextButton(
                    onPressed: _busy ? null : _pickCover,
                    color: scheme.onSurfaceVariant,
                    child: const Text('补一张'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _adjustCover() async {
    final box = widget.coverBox;
    if (box == null || _busy) return;
    final r = await Navigator.of(context).push<Rect?>(
      MaterialPageRoute(
        builder: (_) => StepCropPage(
          source: widget.source,
          imageWidth: widget.imageWidth,
          imageHeight: widget.imageHeight,
          // 封面没有单独记位置，一直用自动检测到的成品图位置当起点。
          // 之前这里写成「有封面就给 null」，导致第二次点「调整」时框退回到
          // 屏幕正中 40% 的兜底值，和成品图完全对不上。
          initial: widget.coverRect,
          stepIndex: 0,
          stepText: '',
          title: '封面图',
        ),
      ),
    );
    if (!mounted || r == null) return;
    setState(() => _busy = true);
    try {
      final old = box[0];
      if (r == Rect.zero) {
        box[0] = null;
        widget.onCoverChanged?.call(null);
        if (old != null) {
          deleteImage(old);
        }
      } else {
        final name = await widget.onRecrop(r, -1);
        if (!mounted) return;
        box[0] = name;
        widget.onCoverChanged?.call(name);
        if (name != null && old != null && old != name) {
          deleteImage(old);
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stepKept = _crops.where((c) => c != null).length;
    // 封面单独算一张：只截到封面、步骤一张都没有，也是"截到了配图"（1.9.93）。
    // 以前只数步骤，这种情形会写成「这张图没截到配图」，跟上面那张封面自相矛盾。
    final coverKept =
        widget.coverBox != null &&
        widget.coverBox!.isNotEmpty &&
        widget.coverBox![0] != null;
    final kept = stepKept + (coverKept ? 1 : 0);
    // 1.9.94：有没有"换一张"这条路，决定提示语能不能这么许诺
    final canPick = widget.onPickStepImage != null;
    final hint = kept == 0
        ? (canPick ? '这张图没截到配图。可以「补一张」，也可以直接完成' : '这张图没截到配图，可以直接完成')
        : (stepKept == 0
              ? (canPick
                    ? '只截到封面，步骤图没找到。原图里有就「框选」，没有就「补一张」'
                    : '只截到封面，步骤图没找到。想补哪一步就点「框选」。')
              : '截了 ' + kept.toString() + ' 张。不满意就点「调整」，四条边都能拖。');
    return Scaffold(
      appBar: appTopBar(
        context,
        title: '检查配图',
        actions: [
          AppTextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(_crops),
            child: const Text('完成'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: scheme.surfaceContainerLow,
            padding: const EdgeInsets.fromLTRB(
              AppSpace.page,
              10,
              AppSpace.page,
              10,
            ),
            child: Text(
              hint,
              style: TextStyle(
                fontSize: AppType.caption,
                height: 1.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                12,
                AppSpace.page,
                24,
              ),
              itemCount: widget.texts.length + 1,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: AppSpace.cardGap),
              itemBuilder: (c, i) {
                if (i == 0) return _coverCard(scheme);
                final idx = i - 1;
                final name = _crops[idx];
                return AppCard(
                  color: scheme.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.small),
                          child: SizedBox(
                            width: 84,
                            height: 84,
                            child: name == null
                                ? ColoredBox(
                                    color: scheme.surfaceContainerHighest,
                                    child: Center(
                                      child: Text(
                                        '无图',
                                        style: TextStyle(
                                          fontSize: AppType.label,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  )
                                : Image.file(
                                    imageFile(name),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => ColoredBox(
                                      color: scheme.surfaceContainerHighest,
                                      child: Center(
                                        child: Text(
                                          '读不到',
                                          style: TextStyle(
                                            fontSize: AppType.label,
                                            color: scheme.error,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '第 ' + (idx + 1).toString() + ' 步',
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                              const SizedBox(height: AppSpace.noteGap),
                              Text(
                                widget.texts[idx].trim().isEmpty
                                    ? '（没有文字）'
                                    : widget.texts[idx],
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: AppType.caption,
                                  height: 1.4,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // 1.9.94：没图的时候给两条真能走的路——在原图里框一块，
                        // 或者换一张照片。只给「框选」时，原图里本来就没有这
                        // 一步的图的人怎么点都是白框。
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            AppTextButton(
                              onPressed: _busy ? null : () => _adjust(idx),
                              color: scheme.onSurface,
                              child: Text(name == null ? '框选' : '调整'),
                            ),
                            if (name == null && widget.onPickStepImage != null)
                              AppTextButton(
                                onPressed: _busy ? null : () => _pickStep(idx),
                                color: scheme.onSurfaceVariant,
                                child: const Text('补一张'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
