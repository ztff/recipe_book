import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../../platform/material_bridge.dart';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/constants.dart';
import '../../core/design_tokens.dart';
import '../../core/dish_kind.dart';
import '../../core/image_tool.dart';
import '../../core/image_stats.dart';
import '../../core/ocr.dart';
import '../../core/ocr_progress.dart';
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
  const RecipeEditPage({super.key, this.recipeId});

  final int? recipeId;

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
    _load();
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
    if (_allowPop) return;
    _allowPop = true;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(result);
    });
  }

  Future<void> _confirmDiscard() async {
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
    if (leave == true && mounted) _popAfterAllow();
  }

  String _trimNum(double v) {
    if ((v - v.roundToDouble()).abs() < 0.001) return v.round().toString();
    return v.toString();
  }

  @override
  void dispose() {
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
    if (_loading) {
      return const Scaffold(body: Center(child: AppProgress.circular()));
    }
    final scheme = Theme.of(context).colorScheme;
    // 1.9.111：有未保存改动时返回要问一句。canPop 恒为 _allowPop，
    // 所以每次返回都会走一次回调——不脏就直接放行，只多一帧。
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _allowPop) return;
        if (!_isDirty) {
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
            if (ocrAvailable)
              AppIconButton(
                tooltip: '从图片识别菜谱',
                onPressed: _ocrBusy ? null : _importFromImage,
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              sliver: SliverList.list(
                children: [
                  if (_ocrBusy) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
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
                              _ocrStatus.isEmpty ? '正在识别…' : _ocrStatus,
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
                    borderRadius: BorderRadius.circular(16),
                    // 1.9.114：空白态里面那两个 Icon + Text 自己会报语义，
                    // 再给一层 label 就成了「加一张成品图\n加一张成品图（可选）」，
                    // 读屏念两遍。有图时块里只有一个 Image，才需要这一句。
                    semanticLabel: _imagePath == null ? null : '换一张成品图',
                    child: Container(
                      height: 150,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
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
                                const SizedBox(height: 6),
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
                                  errorBuilder: (c, e, s) => Container(),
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
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _nameCtrl,
                    textInputAction: TextInputAction.next,
                    label: '菜名',
                    hint: '例如 西红柿炒鸡蛋',
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _descCtrl,
                    maxLines: 2,
                    label: '一句话说明（可选）',
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _tipsCtrl,
                    maxLines: 4,
                    minLines: 1,
                    label: '小贴士（可选）',
                    hint: '火候、替换食材、翻车教训都写这儿',
                  ),
                  const SizedBox(height: 16),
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
                  const SizedBox(height: 16),
                  Text('类型', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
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
                            const SizedBox(height: 2),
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
                  const SizedBox(height: 4),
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
                  const SizedBox(height: 16),
                  Text('难度', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  AppSegmentedButton<int>(
                    segments: [
                      for (var i = 0; i < kDifficultyLabels.length; i++)
                        M3ESegment(value: i + 1, label: kDifficultyLabels[i]),
                    ],
                    selected: {_difficulty},
                    onSelectionChanged: (s) =>
                        setState(() => _difficulty = s.first),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '总用时（分钟）',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 6),
                  AppSelectField<int>(
                    label: '总用时',
                    value: _minuteOptions.contains(_minutes) ? _minutes : 30,
                    items: [
                      for (final m in _minuteOptions) (m, m.toString() + ' 分钟'),
                    ],
                    onChanged: (v) => setState(() => _minutes = v),
                  ),
                  const SizedBox(height: 16),
                  Text('几人份', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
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
                  const SizedBox(height: 16),
                  Text('标签', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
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
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in _tags)
                            AppInputChip(
                              label: Text(t),
                              onDeleted: () => setState(() => _tags.remove(t)),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 22),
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
                  const SizedBox(height: 22),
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
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverReorderableList(
                itemCount: _steps.length,
                onReorderItem: _reorderSteps,
                itemBuilder: (context, index) => KeyedSubtree(
                  key: ObjectKey(_steps[index]),
                  child: _stepCard(index),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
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
