import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../../platform/material_bridge.dart';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/constants.dart';
import '../../core/design_tokens.dart';
import '../../core/recipe_type.dart';
import '../../core/diag.dart';
import '../../core/dish_kind.dart';
import '../../core/image_tool.dart';
import '../../core/image_stats.dart';
import '../../core/link_fetch.dart';
import '../../core/link_recipe.dart';
import '../../core/ocr.dart';
import '../../core/xiaohongshu_ocr.dart';
import '../../core/ocr_progress.dart';
import 'link_import_dialog.dart';
import 'link_verify_page.dart';
import 'xiaohongshu_import_page.dart';
import 'recipe_edit_widgets.dart';
import 'cover_pick.dart';
import 'step_crop_review_page.dart';
import '../../core/paths.dart';
import '../../data/image_store.dart';
import '../../core/pick_image.dart';
import '../../widgets/app_surfaces.dart';
import '../../core/pinyin.dart';
import '../../core/ingredient_rules.dart';
import '../../core/screenshot_parser.dart';
import '../../data/db.dart';
import '../../data/ocr_raw_store.dart';
import '../../data/db_holder.dart';
import '../../widgets/cover_actions.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_chips.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgets/app_dialogs.dart';
import '../../widgets/app_fields.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_bars.dart';
import '../../widgets/app_selects.dart';

class RecipeEditPage extends StatefulWidget {
  const RecipeEditPage({super.key, this.recipeId, this.initialLink});

  final int? recipeId;

  /// 1.9.129：从系统「分享」直接带进来的文本（ACTION_SEND）。
  /// 新建菜谱时进页面就自动开始导入，不用用户再贴一遍。
  final String? initialLink;

  @override
  State<RecipeEditPage> createState() => _RecipeEditPageState();
}

class _RecipeEditPageState extends State<RecipeEditPage> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _tipsCtrl = TextEditingController();
  final _tagCtrl = TextEditingController();
  String _cuisine = '家常';
  String _taste = '咸鲜';
  int _difficulty = 1;
  int _minutes = 30;

  /// 预设时长 + 菜谱自己的时长。老数据里有 35、70 这种不在预设里的值，
  /// 不补进去 DropdownButton 会因为找不到匹配项直接断言失败。
  List<int> get _minuteOptions {
    final list = <int>{
      10,
      15,
      20,
      25,
      30,
      45,
      60,
      90,
      120,
      180,
      _minutes,
    }.toList()..sort();
    return list;
  }

  /// 菜系/口味同理：导入的备份里可能是「粤式」这种预设外的写法，
  /// 必须把它一起放进选项，否则 DropdownButton 会断言失败（release 下显示空白）。
  List<String> get _cuisineOptions =>
      <String>{...kCuisines, if (_cuisine.isNotEmpty) _cuisine}.toList();

  List<String> get _tasteOptions =>
      <String>{...kTastes, if (_taste.isNotEmpty) _taste}.toList();
  int _servings = 2;

  /// 手动选的荤/素/主食（DishKind.name）。空串 = 自动判定。
  String _kind = '';

  /// 1.9.126：界面上的「自动判定」开关状态。
  ///
  /// 为什么不直接拿 `_kind.isEmpty` 当开关值：自动判成「其他」时（「蚂蚁上树」
  /// 这种），关掉开关也没有可沿用的值，`_kind` 仍是空串——让开关去推导就会
  /// 刚拨下又自己弹回去。这个 bool 记"用户要不要自动"，`_kind` 记"选了什么"，
  /// 保存时两者合成一个字段。
  bool _manualKind = false;
  String? _imagePath;

  /// 用户在「检查配图」页里明确表过态（选了某张，或者点了「不要这张」）。
  /// 表过态之后 OCR 流程收尾时不能再拿整图盖掉他的选择——之前
  /// 「不要封面」和「还没设封面」都是 `_imagePath == null`，区分不出来。
  bool _coverDecided = false;
  final List<String> _tags = [];
  final List<IngEdit> _ings = [];
  final List<StepEdit> _steps = [];
  bool _loading = true;
  bool _ocrBusy = false;
  String _ocrStatus = '';

  /// 1.9.128：链接导入进行中（抓页面 / 下图片 / 等人机验证）。
  /// 和 OCR 共用顶部那条进度横幅与 [_ocrStatus] 文案。
  bool _linkBusy = false;

  /// 1.9.111：编辑页有未保存改动时，返回先拦一次。
  /// `_allowPop` 是「已经在放行」的标记——`PopScope` 的 `canPop` 只有在
  /// 重建后才写回 route 的 popDisposition，所以真正的 pop 要等下一帧。
  bool _allowPop = false;

  /// 进页面那一刻的表单指纹，和 `_signature()` 比就知道有没有改过。
  String _baseSig = '';

  /// 识别计时，用来估算剩余时间。只统计本次识别的分片速度。
  Stopwatch? _ocrWatch;

  bool get _isNew => widget.recipeId == null;

  /// 「自动」时按现在表单里的内容判一次，给用户一个参考值。
  /// 用的是和随机挑菜同一套判定，所以这里显示什么，挑菜时就按什么算。
  DishKind get _autoKind => classifyDish(
    name: _nameCtrl.text,
    ingredients: [
      for (final i in _ings)
        if (i.nameCtrl.text.trim().isNotEmpty) i.nameCtrl.text.trim(),
    ],
    tags: _tags,
  );

  @override
  void initState() {
    super.initState();
    diag(
      'edit.initState recipeId=' +
          (widget.recipeId?.toString() ?? 'null') +
          ' linkLen=' +
          ((widget.initialLink?.length) ?? -1).toString(),
    );
    _load();
    final link = widget.initialLink;
    if (link != null && link.trim().isNotEmpty) {
      // 1.9.129：系统分享进来的链接。等第一帧画完再开抓——页面先立起来，
      // 顶栏那条进度横幅才有地方显示；编辑已有菜谱时不自动导入（不覆盖原菜）。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        diag('edit.postFrame importStart mounted=' + mounted.toString());
        if (mounted && widget.recipeId == null) _runLinkImport(link);
      });
    }
  }

  void _load() {
    if (widget.recipeId != null) {
      final d = appDb.detail(widget.recipeId!);
      if (d != null) {
        _nameCtrl.text = d.recipe.name;
        _descCtrl.text = d.recipe.description ?? '';
        _tipsCtrl.text = d.recipe.tips ?? '';
        _cuisine = d.recipe.cuisine;
        _taste = d.recipe.taste;
        _difficulty = d.recipe.difficulty;
        _minutes = d.recipe.minutes;
        _servings = d.recipe.servings;
        // 认不出来的值（老版本写坏的、别处混进来的）当成「自动」：
        // 留着它的话四段按钮一个都不亮，下面却写着「已手动设为其他」，
        // 自相矛盾，保存一次就会把脏值再写回去。
        _kind = dishKindFromCode(d.recipe.kind) == null ? '' : d.recipe.kind;
        // 1.9.126：开关初值由库里那条记录决定——存了具体类型就是手动。
        _manualKind = _kind.isNotEmpty;
        _imagePath = d.recipe.imagePath;
        _tags.addAll(d.recipe.tags);
        for (final i in d.ingredients) {
          _ings.add(
            IngEdit(
              name: i.name,
              qty: i.qty == null ? '' : _trimNum(i.qty!),
              grp: i.grp,
              unit: i.unit ?? '克',
            ),
          );
        }
        for (final s in d.steps) {
          _steps.add(
            StepEdit(
              text: s.text,
              timerSeconds: s.timerSeconds,
              imagePath: s.imagePath,
            ),
          );
        }
      }
    }
    if (_ings.isEmpty) _ings.add(IngEdit());
    if (_steps.isEmpty) _steps.add(StepEdit());
    _baseSig = _signature();
    diag(
      'edit.load ings=' +
          _ings.length.toString() +
          ' steps=' +
          _steps.length.toString(),
    );
    setState(() => _loading = false);
  }

  /// 表单指纹：把所有会被保存的字段串成一个字符串。
  /// 只回答「改没改过」，不做差异比较，所以字段顺序固定、用分隔符防串味。
  String _signature() {
    final b = StringBuffer()
      ..write(_nameCtrl.text.trim())
      ..write('\u0001')
      ..write(_descCtrl.text.trim())
      ..write('\u0001')
      ..write(_tipsCtrl.text.trim())
      ..write('\u0001')
      ..write(_cuisine)
      ..write('\u0001')
      ..write(_taste)
      ..write('\u0001')
      ..write(_difficulty)
      ..write('\u0001')
      ..write(_minutes)
      ..write('\u0001')
      ..write(_servings)
      ..write('\u0001')
      ..write(_kind)
      ..write('\u0001')
      ..write(_imagePath ?? '')
      ..write('\u0001')
      ..write(_tags.join('\u0002'));
    for (final i in _ings) {
      b
        ..write('\u0003')
        ..write(i.grp)
        ..write('\u0004')
        ..write(i.nameCtrl.text.trim())
        ..write('\u0004')
        ..write(i.qtyCtrl.text.trim())
        ..write('\u0004')
        ..write(i.unit.trim());
    }
    for (final s in _steps) {
      b
        ..write('\u0003')
        ..write(s.textCtrl.text.trim())
        ..write('\u0004')
        ..write(s.timerSeconds ?? '')
        ..write('\u0004')
        ..write(s.imagePath ?? '');
    }
    return b.toString();
  }

  bool get _isDirty => _signature() != _baseSig;

  /// 放行并退出：先把 canPop 改成 true 并重建，等这一帧画完再 pop。
  /// 直接 pop 会被 PopScope 再拦一次（route 手上还是旧的 canPop）。
  void _popAfterAllow([Object? result]) {
    diag(
      'edit.popAfterAllow allow=' +
          _allowPop.toString() +
          ' mounted=' +
          mounted.toString(),
    );
    if (_allowPop) return;
    _allowPop = true;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      diag('edit.popAfterAllow frame mounted=' + mounted.toString());
      if (mounted) Navigator.of(context).pop(result);
    });
  }

  Future<void> _confirmDiscard() async {
    diag('edit.confirmDiscard open');
    final leave = await showAppDialog<bool>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('还没保存'),
        content: Text(_isNew ? '刚填的内容还没存下来，返回就没了。' : '刚改的内容还没保存，返回就没了。'),
        actions: [
          AppTextButton(
            muted: true,
            onPressed: () => Navigator.pop(c, false),
            child: const Text('继续编辑'),
          ),
          AppFilledButton(
            danger: true,
            onPressed: () => Navigator.pop(c, true),
            child: const Text('放弃'),
          ),
        ],
      ),
    );
    diag(
      'edit.confirmDiscard result=' +
          leave.toString() +
          ' mounted=' +
          mounted.toString(),
    );
    if (leave == true && mounted) _popAfterAllow();
  }

  String _trimNum(double v) {
    if ((v - v.roundToDouble()).abs() < 0.001) return v.round().toString();
    return v.toString();
  }

  @override
  void dispose() {
    diag('edit.dispose recipeId=' + (widget.recipeId?.toString() ?? 'null'));
    // 带着「撤销」的提示条属于这个页面的临时状态，页面没了就收掉，
    // 否则返回列表后还能点，回调会打到已销毁的 State 上。
    appSnackClear();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _tipsCtrl.dispose();
    _tagCtrl.dispose();
    for (final i in _ings) {
      i.dispose();
    }
    for (final s in _steps) {
      s.dispose();
    }
    super.dispose();
  }

  void _snack(String msg, {VoidCallback? undo}) {
    diag('edit.snack: ' + msg + (undo == null ? '' : ' [undo]'));
    appSnack(
      msg,
      context: context,
      duration: Duration(seconds: undo == null ? 4 : 8),
      actionLabel: undo == null ? null : '撤销',
      onAction: undo,
    );
  }

  Future<void> _pickImage({bool camera = false}) async {
    // 选图 → 缩到 1400 长边 → 16:9 框裁 → 存 JPEG，全在 cover_pick.dart 里，
    // 设置页的「封面缺失」补图走的是同一条链。
    final name = await pickAndCropCover(context, camera: camera);
    if (!mounted || name == null) return;
    // 空串 = 用户在裁剪页点了「不要这张」
    setState(() => _imagePath = name.isEmpty ? null : name);
  }

  /// 点封面时弹「拍一张 / 从相册选 / 移除图片」。详情页不再管封面，
  /// 三个操作都收在这里，桌面端没有相机就不显示「拍一张」。
  Future<void> _coverOptions() async {
    final action = await showCoverActions(
      context,
      allowCamera: Platform.isAndroid || Platform.isIOS,
      hasImage: _imagePath != null,
    );
    if (action == null || !mounted) return;
    switch (action) {
      // 1.9.132：点已有封面 →「调整这张图」：对当前这张重新框 16:9，不再只给换图/移除。
      case CoverAction.edit:
        final cur = _imagePath;
        if (cur == null) return;
        final next = await recropCover(context, cur);
        if (!mounted || next == null) return;
        setState(() => _imagePath = next.isEmpty ? null : next);
      case CoverAction.camera:
        await _pickImage(camera: true);
      case CoverAction.gallery:
        await _pickImage();
      case CoverAction.remove:
        setState(() => _imagePath = null);
    }
  }

  Future<void> _showRawText(String text, {bool downscaled = false}) async {
    final lines = text.split('\n').length;
    await showAppDialog<void>(
      context: context,
      builder: (c) => AppAlertDialog(
        title: const Text('识别到的原始文字'),
        content: SizedBox(
          width: double.maxFinite,
          height: 340,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (downscaled) ...[
                Text(
                  '图很长，已压缩识别；如有漏字，分两段截会更准',
                  style: Theme.of(c).textTheme.bodySmall
                      ?.copyWith(color: Theme.of(c).colorScheme.error),
                ),
                const SizedBox(height: 8),
              ],
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    text,
                    style: Theme.of(c).textTheme.bodyMedium
                        ?.copyWith(height: 1.4),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          AppTextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (c.mounted) Navigator.pop(c);
              _snack('已复制 ' + lines.toString() + ' 行到剪贴板');
            },
            child: const Text('复制全部'),
          ),
          AppTextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<File?> _pickSourceImage() async {
    if (Platform.isAndroid || Platform.isIOS) {
      // 不压缩：长截图被压扁后字就没了，交给切片识别去处理高度
      final f = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (f == null) return null;
      return File(f.path);
    }
    final res = await FilePicker.pickFiles(
      dialogTitle: '选择含菜谱的图片',
      type: FileType.image,
    );
    if (res.isEmpty || res.first.path == null) return null;
    return File(res.first.path!);
  }

  /// 原生每识别完一片回报一次。
  void _onOcrProgress(int done, int total) {
    if (!mounted) return;
    final ms = _ocrWatch?.elapsedMilliseconds ?? 0;
    setState(() => _ocrStatus = ocrProgressText(done, total, ms));
  }

  Future<void> _importFromImage() async {
    setState(() {
      _ocrBusy = true;
      _ocrStatus = '正在准备图片';
    });
    try {
      final file = await _pickSourceImage();
      debugPrint(
        'ocr pick: ' +
            (file == null
                ? 'null(未选到图)'
                : file.path + ' size=' + file.lengthSync().toString()),
      );
      if (file == null) {
        // 选图期间页面可能已经被销毁（返回、被系统回收），这一处以前漏了判断
        if (mounted) setState(() => _ocrBusy = false);
        return;
      }
      if (mounted) setState(() => _ocrStatus = '正在读取图片…');

      // 计时从真正开始识别算起。放到选图之前的话，用户在相册里停留的
      // 几十秒会被算进「每片耗时」，剩余时间能估出四五十秒。
      _ocrWatch = Stopwatch()..start();
      final layout = await recognizeLayout(
        file,
        onProgress: (done, total) => _onOcrProgress(done, total),
      );
      _ocrWatch?.stop();
      if (layout == null) {
        debugPrint('ocr layout null');
        if (!mounted) return;
        setState(() {
          _ocrBusy = false;
          _ocrStatus = '';
        });
        _snack('没读到文字，换张更清晰的图（正对、光足、别糊）');
        return;
      }

      // 用数据库里的规则，设置里改过的分组和单位立刻生效。
      final parsed = parseScreenRecipe(
        layout,
        rules: appDb.ingredientRuleSet(),
      );
      if (parsed.isEmpty) {
        // 解析失败时最需要留档
        await OcrRawStore.save(layout, sourceImage: file.path);
        if (!mounted) return;
        setState(() {
          _ocrBusy = false;
          _ocrStatus = '';
        });
        await _showRawText(layout.plainText, downscaled: layout.downscaled);
        _snack('读到了字，但没认出菜谱结构，可以手动填');
        return;
      }

      // 整图先存一份到应用目录，后面裁步骤图用这份副本
      final stored = await pickAndStoreImage(
        prePicked: file,
        preserveSize: true,
      );
      final src = stored == null ? file : imageFile(stored);

      // 原始行留档，出问题时能在设置里导出来看
      await OcrRawStore.save(
        layout,
        sourceImage: file.path,
        recipeName: parsed.name,
      );

      if (mounted) {
        setState(() => _ocrStatus = '识别完了，正在裁步骤图');
      }
      final rects = <Rect?>[];
      final crops = <String?>[];
      for (var i = 0; i < parsed.steps.length; i++) {
        final rect = parsed.steps[i].imageRect;
        rects.add(rect);
        crops.add(
          rect == null
              ? null
              : await _saveStepCrop(src, rect, i, layout.height),
        );
      }

      if (!mounted) return;
      setState(() {
        _ocrBusy = false;
        _ocrStatus = '';
      });

      // 自动框只是「这一步区域里最大的空白块」，经常框歪。截完先让用户
      // 过一眼，不满意的当场拖四条边重截。
      // 封面先按自动检测的成品图位置裁一张，用户在检查页里还能调
      _coverDecided = false;
      final coverBox = <String?>[
        parsed.coverRect == null
            ? null
            : await _saveStepCrop(src, parsed.coverRect!, -1, layout.height),
      ];
      if (!mounted) return;
      if (crops.any((c) => c != null) || coverBox[0] != null) {
        final reviewed = await Navigator.of(context).push<List<String?>>(
          MaterialPageRoute(
            builder: (_) => StepCropReviewPage(
              source: src,
              imageWidth: layout.width.toDouble(),
              imageHeight: layout.height.toDouble(),
              texts: parsed.steps.map((s) => s.text).toList(),
              rects: rects,
              crops: crops,
              coverBox: coverBox,
              coverRect: parsed.coverRect,
              onCoverChanged: (name) {
                if (mounted) {
                  setState(() {
                    _coverDecided = true;
                    _imagePath = name;
                  });
                }
              },
              onRecrop: (rect, index) =>
                  _saveStepCrop(src, rect, index, layout.height),
              // 1.9.94：长截图里没有这一步的图时，从相册另选一张。存图走
              // pickAndStoreImage(forStep: true)：等比缩到长边 1600 的 JPEG，
              // 不像封面那样从中心裁方块（竖图会上下截断）。
              onPickStepImage: () => pickAndStoreImage(forStep: true),
              // 1.9.95：封面补一张走封面那条链——16:9 框裁完再存，不能整张塞
              onPickCover: () => pickAndCropCover(context),
            ),
          ),
        );
        if (!mounted) return;
        if (reviewed != null) {
          for (var i = 0; i < crops.length && i < reviewed.length; i++) {
            crops[i] = reviewed[i];
          }
        }
      } else {
        // 纯文字长截图：字读到了、结构也认出来了，但一张能裁的图都没有。
        // 以前这里一声不响地回编辑页，用户会以为"识别没成功"（1.9.93）。
        _snack('菜谱填好了。这张图里没有能裁下来的配图，需要的话自己补一张');
      }

      // 直接覆盖表单，不再弹确认框；同时留一份快照给「撤销」。
      final snapshot = _snapshotForm();

      setState(() {
        if (parsed.name != null && parsed.name!.isNotEmpty) {
          _nameCtrl.text = parsed.name!;
        }
        if (parsed.description != null && parsed.description!.isNotEmpty) {
          _descCtrl.text = parsed.description!;
        }
        if (parsed.tips != null && parsed.tips!.isNotEmpty) {
          _tipsCtrl.text = parsed.tips!;
        }
        for (final i in _ings) {
          i.dispose();
        }
        _ings.clear();
        for (final i in parsed.ingredients) {
          _ings.add(
            IngEdit(
              name: i.name,
              qty: i.qty == null ? '' : _trimNum(i.qty!),
              grp: i.group.isEmpty ? '主料' : i.group,
              unit: i.unit ?? (i.qty == null ? '' : '克'),
              low: i.low,
            ),
          );
        }
        for (final s in _steps) {
          s.dispose();
        }
        _steps.clear();
        for (var i = 0; i < parsed.steps.length; i++) {
          _steps.add(
            StepEdit(
              text: parsed.steps[i].text,
              imagePath: i < crops.length ? crops[i] : null,
              low: parsed.steps[i].low,
            ),
          );
        }
        if (_ings.isEmpty) _ings.add(IngEdit());
        if (_steps.isEmpty) _steps.add(StepEdit());
        // 检查配图页里用户已经表过态（包括「不要这张」），别拿源图盖掉
        _imagePath = resolveCoverAfterOcr(
          stored: stored,
          decided: _coverDecided,
          current: _imagePath,
        );
      });
      _snack(
        '已识别 ' +
            parsed.summary +
            (parsed.droppedLines > 0
                ? '，跳过 ' + parsed.droppedLines.toString() + ' 行广告/界面'
                : '') +
            '，检查一下再保存',
        undo: () => _restoreForm(snapshot),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ocrBusy = false;
        _ocrStatus = '';
      });
      _snack('识别失败：' + e.toString());
    }
  }

  /// 1.9.128：从下厨房 / 懒饭 / 豆果 / 美食杰 / 日日煮 / 小红书分享链接导入。
  ///
  /// 流程：贴链接 → 抓页面 →（撞滑块就开内置 WebView 让用户滑一下）→
  /// 解析正文 → 下载封面和每步配图 → 和截图识别一样直接覆盖表单并留撤销快照。
  /// 图片哪一张下不下来只跳过那一张，不挡文字导入。
  Future<void> _importFromLink() async {
    final input = await showLinkImportDialog(context);
    if (!mounted || input == null) return;
    await _runLinkImport(input);
  }

  /// 真正开抓：弹窗输入和系统分享进来共用这一段（1.9.129 拆出来）。
  Future<void> _runLinkImport(String input) async {
    final link = parseRecipeLink(input);
    diag(
      'import.start link=' +
          link.toString() +
          ' busy=' +
          (_linkBusy || _ocrBusy).toString(),
    );
    if (link == null) {
      _snack(
        isWechatMiniProgramLink(input)
            ? kWechatMiniProgramLinkHint
            : '只认得下厨房、懒饭、豆果、美食杰、日日煮、小红书的菜谱链接',
      );
      return;
    }
    if (_linkBusy || _ocrBusy) return;
    final siteName = switch (link.source) {
      RecipeLinkSource.xiachufang => '下厨房',
      RecipeLinkSource.lanfan => '懒饭',
      RecipeLinkSource.douguo => '豆果',
      RecipeLinkSource.meishi => '美食杰',
      RecipeLinkSource.daydaycook => '日日煮',
      RecipeLinkSource.xiaohongshu => '小红书',
    };
    final uri = recipeLinkUri(link);
    setState(() {
      _linkBusy = true;
      _ocrStatus = '正在打开链接…';
    });
    try {
      final sw = Stopwatch()..start();
      LinkRecipeDraft? parsed;
      if (link.source == RecipeLinkSource.xiaohongshu) {
        if (!linkVerifySupported) {
          throw const _LinkImportException('小红书笔记要在手机网页里读取，这台设备打不开；请用手机或截图识别');
        }
        setState(() => _ocrStatus = '正在打开小红书笔记…');
        diag('import.xhs push url=' + uri.toString());
        parsed = await Navigator.of(context).push<LinkRecipeDraft>(
          MaterialPageRoute(builder: (_) => XiaohongshuImportPage(url: uri)),
        );
        diag(
          'import.xhs popped ok=' +
              (parsed != null).toString() +
              ' mounted=' +
              mounted.toString(),
        );
        if (!mounted) return;
        if (parsed == null) {
          throw const _LinkImportException('没读取到小红书笔记，取消导入了');
        }
      } else {
        final res = switch (link.source) {
          RecipeLinkSource.xiachufang => await fetchXiachufangRecipe(uri),
          RecipeLinkSource.lanfan => await fetchLanfanRecipe(uri),
          RecipeLinkSource.douguo => await fetchDouguoRecipe(uri),
          RecipeLinkSource.meishi => await fetchMeishiRecipe(uri),
          RecipeLinkSource.daydaycook => await fetchDaydaycookRecipe(uri),
          RecipeLinkSource.xiaohongshu => const LinkFetchResult.fail(
            LinkFetchError.network,
          ),
        };
        diag(
          'import.fetch done ms=' +
              sw.elapsedMilliseconds.toString() +
              ' htmlLen=' +
              (res.html?.length ?? -1).toString() +
              ' err=' +
              res.error.toString() +
              ' status=' +
              (res.statusCode?.toString() ?? '-'),
        );
        if (!mounted) return;
        var html = res.html;
        if (html == null && res.error == LinkFetchError.humanCheck) {
          if (!linkVerifySupported) {
            throw _LinkImportException(
              '$siteName要求人机验证，这台设备打不开验证页；稍后再试，或用手机导入',
            );
          }
          setState(() => _ocrStatus = '$siteName要人机验证，滑一下…');
          diag('import.verify push');
          html = await Navigator.of(context).push<String>(
            MaterialPageRoute(builder: (_) => LinkVerifyPage(url: uri)),
          );
          diag(
            'import.verify popped htmlLen=' +
                (html?.length ?? -1).toString() +
                ' mounted=' +
                mounted.toString(),
          );
          if (!mounted) return;
          if (html == null) throw const _LinkImportException('没完成人机验证，取消导入了');
        } else if (html == null) {
          throw _LinkImportException(switch (res.error) {
            LinkFetchError.notFound => '没找到这道菜，链接可能失效了',
            LinkFetchError.network => '网络连不上$siteName，检查一下网络',
            LinkFetchError.tooLarge => '$siteName页面内容太大，没法导入',
            _ => '$siteName返回了意外的内容（${res.statusCode ?? '—'}）',
          });
        }

        parsed = switch (link.source) {
          RecipeLinkSource.xiachufang => parseXiachufangHtml(
            html,
            rules: appDb.ingredientRuleSet(),
            sourceUrl: uri.toString(),
          ),
          RecipeLinkSource.lanfan => parseLanfanHtml(
            html,
            rules: appDb.ingredientRuleSet(),
            sourceUrl: uri.toString(),
          ),
          RecipeLinkSource.douguo => parseDouguoHtml(
            html,
            rules: appDb.ingredientRuleSet(),
            sourceUrl: uri.toString(),
          ),
          RecipeLinkSource.meishi => parseMeishiHtml(
            html,
            rules: appDb.ingredientRuleSet(),
            sourceUrl: uri.toString(),
          ),
          RecipeLinkSource.daydaycook => parseDaydaycookHtml(
            html,
            rules: appDb.ingredientRuleSet(),
            sourceUrl: uri.toString(),
          ),
          RecipeLinkSource.xiaohongshu => null,
        };
        if (parsed == null) {
          throw _LinkImportException('页面打开了，但没认出菜谱内容（$siteName可能改版了）');
        }
      }
      var draft = parsed;
      var xhsOcrRan = false;
      if (link.source == RecipeLinkSource.xiaohongshu && ocrAvailable) {
        if (!draft.isVideo &&
            draft.galleryImageUrls.isNotEmpty &&
            !(draft.ingredients.isNotEmpty && draft.steps.isNotEmpty)) {
          xhsOcrRan = true;
          setState(() => _ocrStatus = '正在准备识别笔记图片…');
          draft = await ocrXiaohongshuGallery(
            draft,
            rules: appDb.ingredientRuleSet(),
            onImage: (i, total) {
              if (mounted) {
                setState(() => _ocrStatus = '正在识别笔记图片 ${i + 1}/$total…');
              }
            },
            onProgress: (i, total, done, intraTotal) {
              if (mounted) {
                setState(
                  () => _ocrStatus =
                      '正在识别笔记图片 ${i + 1}/$total（$done/$intraTotal）',
                );
              }
            },
          );
          if (!mounted) return;
        }
      }
      diag(
        'import.parsed ok=true name=' +
            draft.name +
            ' ings=' +
            draft.ingredients.length.toString() +
            ' steps=' +
            draft.steps.length.toString() +
            ' xhsOcr=' +
            xhsOcrRan.toString(),
      );

      // 先把所有文字落进表单，再慢慢下图；中途取消/退出也只是少几张图。
      final totalImgs =
          (draft.coverImageUrl == null ? 0 : 1) +
          draft.steps.where((s) => s.imageUrl != null).length;
      diag('import.images total=' + totalImgs.toString());
      var doneImgs = 0;
      String? coverName;
      if (draft.coverImageUrl != null) {
        setState(() => _ocrStatus = '正在保存图片 1/$totalImgs');
        coverName = await _storeRemoteImage(
          draft.coverImageUrl!,
          forStep: false,
        );
        doneImgs++;
        diag(
          'import.img cover done=' +
              doneImgs.toString() +
              ' name=' +
              (coverName ?? 'null'),
        );
      }
      final stepNames = <String?>[];
      for (final s in draft.steps) {
        if (s.imageUrl == null) {
          stepNames.add(null);
          continue;
        }
        if (mounted) {
          setState(() => _ocrStatus = '正在保存图片 ${doneImgs + 1}/$totalImgs');
        }
        final sn = await _storeRemoteImage(s.imageUrl!, forStep: true);
        stepNames.add(sn);
        doneImgs++;
        if (kDiagBuild) {
          diag(
            'import.img step ' +
                doneImgs.toString() +
                '/' +
                totalImgs.toString() +
                ' name=' +
                (sn ?? 'null'),
          );
        }
      }
      diag('import.imagesAllDone mounted=' + mounted.toString());
      if (!mounted) return;

      final snapshot = _snapshotForm();
      diag('import.commit begin');
      setState(() {
        _linkBusy = false;
        _ocrStatus = '';
        if (draft.name.isNotEmpty) _nameCtrl.text = draft.name;
        if ((draft.description ?? '').isNotEmpty) {
          _descCtrl.text = draft.description!;
        }
        if ((draft.tips ?? '').isNotEmpty) _tipsCtrl.text = draft.tips!;
        for (final i in _ings) {
          i.dispose();
        }
        _ings.clear();
        for (final i in draft.ingredients) {
          _ings.add(
            IngEdit(
              name: i.name,
              qty: i.qty == null ? '' : _trimNum(i.qty!),
              grp: i.group,
              unit: i.unit ?? (i.qty == null ? '' : '克'),
            ),
          );
        }
        for (final s in _steps) {
          s.dispose();
        }
        _steps.clear();
        for (var i = 0; i < draft.steps.length; i++) {
          _steps.add(
            StepEdit(
              text: draft.steps[i].text,
              imagePath: i < stepNames.length ? stepNames[i] : null,
            ),
          );
        }
        if (_ings.isEmpty) _ings.add(IngEdit());
        if (_steps.isEmpty) _steps.add(StepEdit());
        if (coverName != null) _imagePath = coverName;
      });

      diag(
        'import.commit returned steps=' +
            _steps.length.toString() +
            ' ings=' +
            _ings.length.toString(),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        diag('import.commit postFrame mounted=' + mounted.toString());
      });

      final gotImgs =
          (coverName != null ? 1 : 0) +
          stepNames.where((n) => n != null).length;
      if (link.source == RecipeLinkSource.xiaohongshu) {
        final sb = StringBuffer('已读取小红书「${draft.name}」');
        final hasRecipe =
            draft.ingredients.isNotEmpty || draft.steps.isNotEmpty;
        if (hasRecipe) {
          sb.write(
            xhsOcrRan
                ? '：图片文字识别出 ${draft.ingredients.length} 条用料、'
                      '${draft.steps.length} 步'
                : '：正文里识别出 ${draft.ingredients.length} 条用料、'
                      '${draft.steps.length} 步',
          );
        } else if (draft.isVideo) {
          sb.write('的标题和封面（视频笔记不做画面识别，用料和步骤请手动补充后保存）');
        } else if (xhsOcrRan) {
          sb.write('的标题和封面，图片里没认出菜谱结构，用料和步骤请手动补充后保存');
        } else {
          sb.write('的标题和正文，用料和步骤请手动补充后保存');
        }
        if (totalImgs > 0) sb.write('，共 $gotImgs/$totalImgs 张图');
        if (hasRecipe) sb.write('，检查一下再保存');
        _snack(sb.toString(), undo: () => _restoreForm(snapshot));
      } else {
        final sb = StringBuffer(
          '已从链接导入「${draft.name}」：${draft.ingredients.length} 条用料、'
          '${draft.steps.length} 步',
        );
        if (totalImgs > 0) sb.write('、$gotImgs 张图');
        if (gotImgs < totalImgs) sb.write('（${totalImgs - gotImgs} 张没下下来）');
        sb.write('，检查一下再保存');
        _snack(sb.toString(), undo: () => _restoreForm(snapshot));
      }
      diag('import.finished');
    } on _LinkImportException catch (e) {
      diag('import.linkError ' + e.message);
      if (!mounted) return;
      setState(() {
        _linkBusy = false;
        _ocrStatus = '';
      });
      _snack(e.message);
    } catch (e, st) {
      diag(
        'import.error ' +
            e.toString() +
            '\n' +
            st.toString().split('\n').take(6).join('\n'),
      );
      if (!mounted) return;
      setState(() {
        _linkBusy = false;
        _ocrStatus = '';
      });
      _snack('导入失败：$e');
    }
  }

  /// 下载一张网络图 → 走现有存图链（封面缩 1400 / 步骤图缩 1600）。
  /// 失败返回 null（跳过这张图）。文件读写都在 core/pick_image 里，UI 层不碰盘。
  Future<String?> _storeRemoteImage(String url, {required bool forStep}) async {
    final bytes = await downloadLinkImage(url);
    if (bytes == null || bytes.isEmpty) return null;
    return storeImageBytes(bytes, forStep: forStep);
  }

  /// 导入前的表单快照，用于撤销。
  List<Object?> _snapshotForm() => [
    _nameCtrl.text,
    _descCtrl.text,
    [
      for (final i in _ings)
        [i.nameCtrl.text, i.qtyCtrl.text, i.unit, i.grp, i.low],
    ],
    [
      for (final s in _steps)
        [s.textCtrl.text, s.timerSeconds, s.imagePath, s.low],
    ],
    _imagePath,
    _tipsCtrl.text,
  ];

  void _restoreForm(List<Object?> snap) {
    if (!mounted) return;
    setState(() {
      _nameCtrl.text = snap[0] as String;
      _descCtrl.text = snap[1] as String;
      final ings = snap[2] as List;
      for (final i in _ings) {
        i.dispose();
      }
      _ings.clear();
      for (final raw in ings) {
        final v = raw as List;
        _ings.add(
          IngEdit(
            name: v[0] as String,
            qty: v[1] as String,
            grp: v[3] as String,
            unit: v[2] as String,
            low: v.length > 4 && v[4] == true,
          ),
        );
      }
      final steps = snap[3] as List;
      for (final s in _steps) {
        s.dispose();
      }
      _steps.clear();
      for (final raw in steps) {
        final v = raw as List;
        _steps.add(
          StepEdit(
            text: v[0] as String,
            timerSeconds: v[1] as int?,
            imagePath: v[2] as String?,
            low: v.length > 3 && v[3] == true,
          ),
        );
      }
      _imagePath = snap[4] as String?;
      _tipsCtrl.text = snap[5] as String;
      if (_ings.isEmpty) _ings.add(IngEdit());
      if (_steps.isEmpty) _steps.add(StepEdit());
    });
    _snack('已还原到导入前');
  }

  Future<String?> _saveStepCrop(
    File source,
    Rect rect,
    int index,
    int sourceHeight,
  ) async {
    final prefix = index < 0 ? 'cover_' : 'step_';
    final name =
        prefix +
        DateTime.now().millisecondsSinceEpoch.toString() +
        '_' +
        index.toString() +
        '.jpg';
    final finalPath = imageFullPath(name);
    // cropRegionToFile 只能写 PNG（Flutter 的 toByteData 只支持 PNG），
    // 先落临时文件再让原生转成 JPEG。步骤图是照片，PNG 一张要 1 MB 多。
    final tmp = finalPath + '.tmp.png';
    final ok = await cropRegionToFile(
      source,
      rect,
      tmp,
      sourceHeight: sourceHeight,
    );
    if (!ok) return null;
    // 1.9.93：自动框常框到长截图的留白，裁出来是纯色一块（第 16 页封面缩略图
    // 是一块白就是这么来的）。纯色块不占图位，复核页显示「无图 / 框选」。
    if (await isBlankImage(File(tmp))) {
      deleteTempFile(tmp);
      return null;
    }
    final n = await shrinkToJpeg(tmp, finalPath);
    if (n == null) {
      // 转码失败就把 PNG 留下，图不能丢
      promoteTempImage(tmp, name);
      return name;
    }
    deleteTempFile(tmp);
    return name;
  }

  void _addTag() {
    final v = _tagCtrl.text.trim();
    if (v.isEmpty) return;
    if (!_tags.contains(v)) setState(() => _tags.add(v));
    _tagCtrl.clear();
  }

  Future<void> _save() async {
    diag('edit.save tapped');
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _snack('先给这道菜起个名字');
      return;
    }
    final ings = <DraftIngredient>[];
    for (final e in _ings) {
      final n = e.nameCtrl.text.trim();
      if (n.isEmpty) continue;
      final raw = e.qtyCtrl.text.trim();
      final q = raw.isEmpty ? null : double.tryParse(raw);
      ings.add(
        DraftIngredient(
          name: n,
          grp: e.grp,
          qty: q,
          unit: e.unit.trim().isEmpty ? null : e.unit.trim(),
        ),
      );
    }
    final steps = <DraftStep>[];
    for (final s in _steps) {
      final t = s.textCtrl.text.trim();
      if (t.isEmpty) continue;
      steps.add(
        DraftStep(
          text: t,
          timerSeconds: s.timerSeconds,
          imagePath: s.imagePath,
        ),
      );
    }
    if (steps.isEmpty) {
      _snack('至少写一个步骤');
      return;
    }
    final desc = _descCtrl.text.trim();
    final draft = RecipeDraft(
      id: widget.recipeId,
      name: name,
      description: desc.isEmpty ? null : desc,
      cuisine: _cuisine,
      taste: _taste,
      difficulty: _difficulty,
      minutes: _minutes,
      servings: _servings,
      imagePath: _imagePath,
      tips: _tipsCtrl.text.trim().isEmpty ? null : _tipsCtrl.text.trim(),
      tags: List<String>.from(_tags),
      // 1.9.126：开关关着就存空串（= 自动判定），别把"手动模式但还没点"的
      // 空值当成一个有效选择写回去。
      kind: _manualKind ? _kind : '',
      ingredients: ings,
      steps: steps,
    );
    // 保存前记下旧的图片，保存后再删。编辑时换封面/换步骤图会留下旧文件，
    // 但中途放弃编辑时不能删，所以只能等到这里。
    final before = <String>{};
    if (widget.recipeId != null) {
      final d = appDb.detail(widget.recipeId!);
      if (d != null) {
        if (d.recipe.imagePath != null) before.add(d.recipe.imagePath!);
        for (final s in d.steps) {
          if (s.imagePath != null) before.add(s.imagePath!);
        }
      }
    }
    final savedId = appDb.saveRecipe(draft, searchKey(name));
    diag(
      'edit.save saved id=' +
          savedId.toString() +
          ' steps=' +
          steps.length.toString(),
    );
    if (before.isNotEmpty) {
      final after = appDb.referencedImages();
      for (final n in before) {
        if (!after.contains(n)) await deleteImageQuietly(n);
      }
    }
    if (!mounted) return;
    _popAfterAllow(savedId);
  }

  @override
  Widget build(BuildContext context) {
    diag(
      'edit.build loading=' +
          _loading.toString() +
          ' busy=' +
          (_linkBusy || _ocrBusy).toString() +
          ' ings=' +
          _ings.length.toString() +
          ' steps=' +
          _steps.length.toString(),
    );
    if (_loading) {
      return const Scaffold(body: Center(child: AppProgress.circular()));
    }
    final scheme = Theme.of(context).colorScheme;
    // 1.9.111：有未保存改动时返回要问一句。canPop 恒为 _allowPop，
    // 所以每次返回都会走一次回调——不脏就直接放行，只多一帧。
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        diag(
          'edit.popInvoked didPop=' +
              didPop.toString() +
              ' allow=' +
              _allowPop.toString(),
        );
        if (didPop || _allowPop) return;
        var dirty = true;
        try {
          dirty = _isDirty;
        } catch (e, st) {
          diag(
            'edit.popInvoked isDirty threw ' +
                e.toString() +
                '\n' +
                st.toString().split('\n').take(6).join('\n'),
          );
        }
        diag('edit.popInvoked dirty=' + dirty.toString());
        if (!dirty) {
          _popAfterAllow();
          return;
        }
        _confirmDiscard();
      },
      child: Scaffold(
        appBar: appTopBar(
          context,
          title: _isNew ? '记一道菜' : '编辑菜谱',
          actions: [
            // 1.9.128：从下厨房分享链接导入（封面 + 步骤图一起下）。
            AppIconButton(
              tooltip: '从链接导入菜谱',
              onPressed: (_ocrBusy || _linkBusy) ? null : _importFromLink,
              icon: _linkBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: AppProgress.circular(size: 18, strokeWidth: 2),
                    )
                  : const Icon(Icons.link),
            ),
            if (ocrAvailable)
              AppIconButton(
                tooltip: '从图片识别菜谱',
                onPressed: (_ocrBusy || _linkBusy) ? null : _importFromImage,
                icon: _ocrBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: AppProgress.circular(size: 18, strokeWidth: 2),
                      )
                    : const Icon(Icons.document_scanner_outlined),
              ),
            AppTextButton(onPressed: _save, child: const Text('保存')),
          ],
        ),
        body: CustomScrollView(
          slivers: [
            SliverPadding(
              // 1.9.127 A3 批二：16 → AppSpace.page，与首页/统计/选菜对齐。
              padding: const EdgeInsets.fromLTRB(
                AppSpace.page,
                8,
                AppSpace.page,
                0,
              ),
              sliver: SliverList.list(
                children: [
                  if (_ocrBusy || _linkBusy) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: AppSpace.cardGap),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: AppProgress.circular(
                              size: 16,
                              strokeWidth: 2,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _ocrStatus.isEmpty
                                  ? (_linkBusy ? '正在导入…' : '正在识别…')
                                  : _ocrStatus,
                              style: TextStyle(
                                color: scheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  // 1.9.100：这块 150 高的封面卡以前是裸 GestureDetector，
                  // 点一下弹选项、但按下去屏幕上什么都不动。换 AppTappable 补一层
                  // 按下的状态色（圆角跟着卡片的 16 走）。
                  AppTappable(
                    onTap: _coverOptions,
                    borderRadius: BorderRadius.circular(AppRadius.field),
                    // 1.9.114：空白态里面那两个 Icon + Text 自己会报语义，
                    // 再给一层 label 就成了「加一张成品图\n加一张成品图（可选）」，
                    // 读屏念两遍。有图时块里只有一个 Image，才需要这一句。
                    semanticLabel: _imagePath == null ? null : '换一张成品图',
                    child: Container(
                      height: 150,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppRadius.field),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _imagePath == null
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.add_photo_alternate_outlined,
                                  size: 32,
                                  color: scheme.onSurfaceVariant,
                                ),
                                const SizedBox(height: AppSpace.pair),
                                Text(
                                  '加一张成品图（可选）',
                                  style: TextStyle(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            )
                          : Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.file(
                                  imageFile(_imagePath!),
                                  fit: BoxFit.cover,
                                  errorBuilder: (c, e, s) {
                                    diag('edit.coverImgErr ' + e.toString());
                                    return Container();
                                  },
                                ),
                                Positioned(
                                  right: 8,
                                  top: 8,
                                  child: AppIconButton(
                                    variant: AppIconButtonVariant.tonal,
                                    onPressed: () =>
                                        setState(() => _imagePath = null),
                                    icon: const Icon(Icons.close),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                  // 1.9.127（A6）：表单字段之间一律 16。
                  //
                  // 原来是：封面→菜名 16、菜名→说明 12、说明→小贴士 12、
                  // 小贴士→菜系 16、菜系→类型 16，往后全 16 —— 只有中间两个
                  // 12，没有注释。12 大概是"这三个框长得一样，挨紧点能读成一组"，
                  // 可它们在 135% 下各自带着 filled 底和 16 圆角，12 反而让
                  // 三行糊成一整块大输入区。统一 16 之后：字段是字段，
                  // 组与组的界线交给那圈标签（labelLarge + 6）去说。
                  const SizedBox(height: AppSpace.lg),
                  // 1.9.132（A）：输入文字不再沿用 M3E 基线 bodyLarge（16/24/0.5），
                  // 逐项对齐浏览页的字号、行高、字距。
                  AppTextField(
                    controller: _nameCtrl,
                    textInputAction: TextInputAction.next,
                    label: '菜名',
                    hint: '例如 西红柿炒鸡蛋',
                    // 1.9.133：与浏览页菜名共用 RecipeType.name。
                    textStyle: RecipeType.name,
                  ),
                  const SizedBox(height: AppSpace.lg),
                  AppTextField(
                    controller: _descCtrl,
                    maxLines: 2,
                    label: '一句话说明（可选）',
                    // 1.9.133：与浏览页说明/小贴士共用 RecipeType.prose。
                    textStyle: RecipeType.prose,
                  ),
                  const SizedBox(height: AppSpace.lg),
                  AppTextField(
                    controller: _tipsCtrl,
                    maxLines: 4,
                    minLines: 1,
                    label: '小贴士（可选）',
                    hint: '火候、替换食材、翻车教训都写这儿',
                    // 1.9.133：与浏览页说明/小贴士共用 RecipeType.prose。
                    textStyle: RecipeType.prose,
                  ),
                  const SizedBox(height: AppSpace.lg),
                  Row(
                    children: [
                      Expanded(
                        child: AppSelectField<String>(
                          label: '菜系',
                          value: _cuisine,
                          items: [for (final c in _cuisineOptions) (c, c)],
                          onChanged: (v) => setState(() => _cuisine = v),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AppSelectField<String>(
                          label: '口味',
                          value: _taste,
                          items: [for (final t in _tasteOptions) (t, t)],
                          onChanged: (v) => setState(() => _taste = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.lg),
                  Text('类型', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: AppSpace.pair),
                  // 1.9.126：「自动」以前和荤 / 素 / 主食并列在同一排分段里。
                  // 一个说的是"怎么定"，三个说的是"定成了什么"，同权并列容易被
                  // 读成第四种类型（1.9.125 全量测绘）。拆成两层：先问要不要自动，
                  // 关掉才出现三档。
                  //
                  // 这里不用 AppSwitchTile：它底下是 `M3EListItem`，会自带一截
                  // 行内左内距（约 20dp），「自动判定」和下面的「菜系 / 难度」
                  // 拉不齐。`contentPadding: zero` 只去外层，去不掉那一截。
                  // 这一行自己拼：左侧两行字 + 右侧开关，左边界就是页面边界。
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '自动判定',
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                            const SizedBox(height: AppSpace.titleGap),
                            Text(
                              '按菜名和用料猜：' + dishKindLabel(_autoKind),
                              style: appRowSubtitle(context),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
                      M3ESwitch(
                        value: !_manualKind,
                        onChanged: (v) => setState(() {
                          _manualKind = !v;
                          if (_manualKind) {
                            final c = dishKindCode(_autoKind);
                            // 自动判成「其他」时不留默认值：硬猜一个比空着更烦人，
                            // 三档都不亮，等用户自己点一下。
                            _kind = c == 'unknown' ? '' : c;
                          } else {
                            _kind = '';
                          }
                        }),
                      ),
                    ],
                  ),
                  if (_manualKind) ...[
                    const SizedBox(height: 8),
                    AppSegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        M3ESegment(value: 'meat', label: '荤'),
                        M3ESegment(value: 'veg', label: '素'),
                        M3ESegment(value: 'staple', label: '主食'),
                      ],
                      selected: _kind.isEmpty ? <String>{} : {_kind},
                      onSelectionChanged: (s) =>
                          setState(() => _kind = s.first),
                    ),
                  ],
                  const SizedBox(height: AppSpace.noteGap),
                  // 1.9.68：这行是"这个控件怎么定的"说明，此前 bodySmall + outline，
                  // 深色 135% 下几乎看不见。改用 AppNote（13 / 行高 1.6 / 同色）。
                  //
                  // 1.9.126：自动模式下这句和开关副标题重复了（副标题已经写着
                  // "按菜名和用料猜：X"），只有手动模式才需要解释后果；
                  // 手动但一个都没选（自动判成「其他」）时提示去点一下。
                  if (_manualKind)
                    AppNote(
                      _kind.isEmpty
                          ? '这道菜从名字和用料看不出来，选一个吧'
                          : '已手动设为「' +
                                dishKindLabel(
                                  dishKindFromCode(_kind) ?? DishKind.unknown,
                                ) +
                                '」，随机挑菜的荤素搭配按这个算',
                      padding: const EdgeInsets.only(top: 8),
                    ),
                  const SizedBox(height: AppSpace.lg),
                  Text('难度', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: AppSpace.pair),
                  AppSegmentedButton<int>(
                    segments: [
                      for (var i = 0; i < kDifficultyLabels.length; i++)
                        M3ESegment(value: i + 1, label: kDifficultyLabels[i]),
                    ],
                    selected: {_difficulty},
                    onSelectionChanged: (s) =>
                        setState(() => _difficulty = s.first),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  // 1.9.127（B5）：这里原来还有一行外层标签「总用时（分钟）」，
                  // 加上槽内浮标签「总用时」和值「30 分钟」，同一件事在
                  // 一条 60dp 的带子里说了三遍。上面「菜系」「口味」两个下拉
                  // 都只靠浮标签说话，这个字段和它们并排，本来就该一样——
                  // 单位由选项文字（「30 分钟」）交代，不必再进标题。
                  AppSelectField<int>(
                    label: '总用时',
                    value: _minuteOptions.contains(_minutes) ? _minutes : 30,
                    items: [
                      for (final m in _minuteOptions) (m, m.toString() + ' 分钟'),
                    ],
                    onChanged: (v) => setState(() => _minutes = v),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  Text('几人份', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: AppSpace.pair),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (var i = 1; i <= 6; i++)
                        AppChoiceChip(
                          label: Text(i.toString() + ' 人'),
                          selected: _servings == i,
                          onSelected: (_) => setState(() => _servings = i),
                        ),
                      // 数据层允许到 20（导入的菜谱常有 8、10 人份）。只给 1~6 的话
                      // 打开 8 人份的菜谱一个都不选中，也改不回去。
                      // 0 = 「没选」，只用来让这一项显示成「更多」。
                      AppSelectInline<int>(
                        value: _servings >= 7 ? _servings.clamp(7, 20) : 0,
                        hint: '更多',
                        items: [
                          for (var i = 7; i <= 20; i++)
                            (i, i.toString() + ' 人'),
                        ],
                        onChanged: (v) => setState(() => _servings = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.lg),
                  Text('标签', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: AppSpace.pair),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          controller: _tagCtrl,
                          hint: '快手 / 下饭 / 招待…',
                          onSubmitted: (_) => _addTag(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppFilledButton.tonal(
                        onPressed: _addTag,
                        child: const Text('加'),
                      ),
                    ],
                  ),
                  if (_tags.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: AppSpace.pair,
                        runSpacing: AppSpace.pair,
                        children: [
                          for (final t in _tags)
                            AppInputChip(
                              label: Text(t),
                              onDeleted: () => setState(() => _tags.remove(t)),
                            ),
                        ],
                      ),
                    ),
                  // 1.9.127（A6）：「食材」「步骤」是**分组标题**（带图标的小标题，
                  // `EditSectionHeader`），不是详情页那种大段标题，所以走
                  // `groupTop` 24，不是 `section` 32。与外观页「菜谱列表」同档。
                  const SizedBox(height: AppSpace.groupTop),
                  EditSectionHeader(
                    icon: Icons.egg_alt_outlined,
                    title: '食材',
                    actions: [
                      EditSectionAction(
                        Icons.auto_fix_high,
                        '整理',
                        _applyRulesToForm,
                      ),
                      EditSectionAction(
                        Icons.add,
                        '加一行',
                        () => setState(() => _ings.add(IngEdit())),
                      ),
                    ],
                  ),
                  for (var i = 0; i < _ings.length; i++) _ingRow(i),
                  const SizedBox(height: AppSpace.groupTop),
                  EditSectionHeader(
                    icon: Icons.format_list_numbered,
                    title: '步骤',
                    actions: [
                      EditSectionAction(
                        Icons.add,
                        '加一步',
                        () => setState(() => _steps.add(StepEdit())),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
              sliver: SliverReorderableList(
                itemCount: _steps.length,
                onReorderItem: _reorderSteps,
                itemBuilder: (context, index) => KeyedSubtree(
                  key: ObjectKey(_steps[index]),
                  child: _stepCard(index),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSpace.section)),
          ],
        ),
      ),
    );
  }

  Widget _ingRow(int index) {
    final e = _ings[index];
    return IngredientEditRow(
      value: e,
      onPickGroup: () async {
        final picked = await _askChoice(
          title: '用料分组',
          options: kIngredientGroups,
          current: e.grp,
          hint: '自定义分组',
        );
        if (picked != null && mounted) setState(() => e.grp = picked);
      },
      onPickUnit: () async {
        final picked = await _askChoice(
          title: '单位',
          options: kUnits,
          current: e.unit,
          hint: '自定义单位',
          allowEmpty: true,
        );
        if (picked != null && mounted) setState(() => e.unit = picked);
      },
      onRemove: () => setState(() {
        _ings.removeAt(index);
        e.dispose();
        if (_ings.isEmpty) _ings.add(IngEdit());
      }),
      onClearLow: () => setState(() => e.low = false),
    );
  }

  /// 拖动排序后重排步骤。保存时是按列表顺序生成 step_index 的，所以只动列表顺序。
  /// onReorderItem 给的 newIndex 已经是「移除旧位置后」的下标，不用再修正。
  void _reorderSteps(int oldIndex, int newIndex) {
    // 拖回原位不用动：removeAt + insert 同位置虽然结果一样，但会白白
    // 触发一次重建（各步骤的计时器状态全靠重建保持，能省就省）。
    if (oldIndex == newIndex) return;
    setState(() {
      final moved = _steps.removeAt(oldIndex);
      _steps.insert(newIndex, moved);
    });
  }

  Widget _stepCard(int index) {
    final s = _steps[index];
    return StepEditCard(
      index: index,
      value: s,
      onPickImage: () => _pickStepImage(index),
      onEditImage: () => _editStepImage(index),
      onClearImage: () => setState(() => s.imagePath = null),
      onTimerSelected: (opt) => setState(() => s.timerSeconds = opt),
      onCustomTimer: () => _pickCustomTimer(index),
      onRemove: () => setState(() {
        _steps.removeAt(index);
        s.dispose();
        if (_steps.isEmpty) _steps.add(StepEdit());
      }),
      onClearLow: () => setState(() => s.low = false),
    );
  }

  /// 按识别规则重排当前表单：用料分组、缺的单位，以及步骤的换行。
  /// 只改这一份表单，保存才落库。
  void _applyRulesToForm() {
    final rules = appDb.ingredientRuleSet();
    var touched = 0;
    setState(() {
      for (final e in _ings) {
        final name = e.nameCtrl.text.trim();
        if (name.isEmpty) continue;
        final rule = rules.lookup(name);
        if (rule != null) {
          if (rule.grp.isNotEmpty && e.grp != rule.grp) {
            e.grp = rule.grp;
            touched++;
          }
          if (rule.unit.isNotEmpty && e.unit.trim().isEmpty) {
            e.unit = rule.unit;
            touched++;
          }
        }
        // 「开水一」+ 壶 这种，把尾巴上的数字还原成数量
        final qty = double.tryParse(e.qtyCtrl.text.trim());
        final fixed = splitTrailingQuantity(name, e.unit, qty);
        if (fixed.name != name) {
          e.nameCtrl.text = fixed.name;
          touched++;
        }
        if (fixed.qty != null && qty == null) {
          e.qtyCtrl.text = _trimNum(fixed.qty!);
          touched++;
        }
      }
      for (final s in _steps) {
        final text = s.textCtrl.text;
        final fixed = joinBySentence(text.split('\n'));
        if (fixed != text) {
          s.textCtrl.text = fixed;
          touched++;
        }
      }
    });
    _snack(touched == 0 ? '已经是整理好的状态了' : '整理了 ' + touched.toString() + ' 处');
  }

  /// 分组 / 单位这类「常用几个 + 想自己填也行」的选择。
  Future<String?> _askChoice({
    required String title,
    required List<String> options,
    required String current,
    String hint = '自定义',
    bool allowEmpty = false,
  }) async {
    // 不自己 new TextEditingController：弹窗 pop 之后退场动画还在跑，
    // 输入框仍可能重建，控制器一 dispose 就会 "used after dispose"。
    // AppFormField 自己管控制器，值用 onChanged 接住。
    var typed = '';
    final result = await M3EBottomSheet.show<String>(
      context,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (allowEmpty)
                      AppChoiceChip(
                        label: const Text('无'),
                        selected: current.isEmpty,
                        onSelected: (_) => Navigator.of(ctx).pop(''),
                      ),
                    for (final o in options)
                      AppChoiceChip(
                        label: Text(o),
                        selected: o == current,
                        onSelected: (_) => Navigator.of(ctx).pop(o),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: AppFormField(
                        textInputAction: TextInputAction.done,
                        onChanged: (v) => typed = v,
                        onSubmitted: (v) {
                          final t = v.trim();
                          if (t.isNotEmpty) Navigator.of(ctx).pop(t);
                        },
                        label: hint,
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppFilledButton(
                      onPressed: () {
                        final t = typed.trim();
                        if (t.isNotEmpty) Navigator.of(ctx).pop(t);
                      },
                      child: const Text('确定'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return result;
  }

  Future<void> _pickStepImage(int index) async {
    // 步骤图要等比缩放，不能走封面那套「中心裁方块」
    final stored = await pickAndStoreImage(forStep: true);
    if (stored == null) return;
    if (!mounted) return;
    setState(() => _steps[index].imagePath = stored);
  }

  /// 1.9.132：点步骤图（已有图）→「调整这张图 / 换一张 / 移除图片」。
  Future<void> _editStepImage(int index) async {
    final cur = _steps[index].imagePath;
    if (cur == null) return;
    // 动图不提供「调整这张图」：裁剪重编码只剩第一帧。
    final animated = isAnimatedImageFile(imageFile(cur));
    final action = await showStepImageActions(context, allowEdit: !animated);
    if (!mounted || action == null) return;
    switch (action) {
      case StepImageAction.edit:
        final next = await recropStepImage(context, cur, stepIndex: index);
        if (!mounted || next == null) return;
        setState(() => _steps[index].imagePath = next.isEmpty ? null : next);
      case StepImageAction.replace:
        await _pickStepImage(index);
      case StepImageAction.remove:
        setState(() => _steps[index].imagePath = null);
    }
  }

  Future<void> _pickCustomTimer(int index) async {
    final current = _steps[index].timerSeconds ?? 300;
    // 同样不手搓 controller：对话框退场期间输入框还会重建，提前
    // dispose 会炸，不 dispose 又漏；AppFormField 自己管生命周期。
    var hText = (current ~/ 3600).toString();
    var mText = ((current % 3600) ~/ 60).toString();
    var sText = (current % 60).toString().padLeft(2, '0');
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AppAlertDialog(
        title: const Text('自定义计时'),
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Expanded(
              child: AppFormField(
                initialValue: hText,
                keyboardType: TextInputType.number,
                onChanged: (v) => hText = v,
                label: '时',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppFormField(
                initialValue: mText,
                keyboardType: TextInputType.number,
                onChanged: (v) => mText = v,
                label: '分',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppFormField(
                initialValue: sText,
                keyboardType: TextInputType.number,
                onChanged: (v) => sText = v,
                label: '秒',
              ),
            ),
          ],
        ),
        actions: [
          AppTextButton(
            muted: true,
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          AppFilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final h = int.tryParse(hText.trim()) ?? 0;
    final m = int.tryParse(mText.trim()) ?? 0;
    final s = int.tryParse(sText.trim()) ?? 0;
    final total = (h * 3600 + m * 60 + s).clamp(5, 24 * 3600);
    if (mounted) setState(() => _steps[index].timerSeconds = total);
  }
}

/// OCR 流程收尾时该用哪个封面文件。
///
/// 用户在「检查配图」页里表过态（选了某张，或者明确「不要这张」）就完全
/// 听他的；只有他从没表过态时，才拿刚存下的整图当封面兜底。
/// 「明确不要」和「还没设」都是 null，靠 [decided] 区分。
String? resolveCoverAfterOcr({
  required String? stored,
  required bool decided,
  required String? current,
}) {
  if (decided) return current;
  return current ?? stored;
}

/// 1.9.128：链接导入里可以直接给用户看的中文错误。
class _LinkImportException implements Exception {
  const _LinkImportException(this.message);
  final String message;
}
