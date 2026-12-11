import 'dart:async';
import 'dart:io';

import '../../platform/material_bridge.dart';

import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/app_settings.dart';
import '../../core/constants.dart';
import '../../core/design_tokens.dart';
import '../../core/motion.dart';
import '../../core/cook_notify.dart';
import '../../core/cook_timer.dart';
import '../../core/paths.dart';
import '../../data/image_store.dart';
import '../../core/servings_scale.dart';
import '../../core/theme.dart';
import '../../widgets/photo_viewer.dart';
import '../../data/db.dart';
import '../../data/db_holder.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/app_floating_action_bar.dart';
import 'step_fit.dart';
import '../../widgets/app_controls.dart';
import '../../widgets/app_chips.dart';
import '../../widgets/press_scale.dart';
import '../../widgets/sweep_highlight.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../widgets/app_dialogs.dart';
import '../../widgets/app_fields.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_bars.dart';

class CookModePage extends StatefulWidget {
  const CookModePage({super.key, required this.detail});

  final RecipeDetail detail;

  @override
  State<CookModePage> createState() => _CookModePageState();
}

class _CookModePageState extends State<CookModePage>
    with WidgetsBindingObserver {
  final _pc = PageController();
  final _focus = FocusNode();
  int _index = 0;

  /// 每个步骤一个计时器，可以同时在跑好几个：
  /// 炖汤的 40 分钟开着，翻到下一步炒菜再开一个 2 分钟，互不打断。
  final CookTimerSet _timers = CookTimerSet();

  /// 只用一个 ticker 驱动所有计时器，50 毫秒粒度只影响「到点」的判定精度，
  /// 剩余时间本身是从截止时间戳现算的，不会因为 tick 间隔累积误差。
  Timer? _ticker;

  /// 1.9.101：ticker 每 500ms 响一次，但真正需要重画的只有两处读数——
  /// 其它步骤的剩余时间、当前步的计时胶囊。原来直接 `setState` 整页重建，
  /// 做菜页那棵子树（PageView + 每步正文 + 两个胶囊 + 底部按钮）每半秒重跑
  /// 一遍 build/layout。改成只推一个计数器，读数外面套
  /// `ValueListenableBuilder`，页面主体不再参与。
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);

  /// 应用是不是在前台。切到后台后到点提醒交给系统通知，
  /// 这里就不再响铃震动，免得到点响两遍。
  bool _foreground = true;

  /// 每一步「到点扫光」播了几轮（1.8.93）。值当 key 用：同一个步骤第二次
  /// 到点要重新播一遍，key 变了组件才会重建、动画才会从头走。
  final Map<int, int> _dings = {};

  List<StepRow> get _steps => widget.detail.steps;

  /// 做菜时的份量。null 表示按菜谱原始份量。退出就丢，不改配方。
  int? _servingsOverride;

  int get _shownServings => _servingsOverride ?? widget.detail.recipe.servings;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;

  void _bumpServings(int delta) {
    final base = widget.detail.recipe.servings;
    final next = (_shownServings + delta).clamp(kMinServings, kMaxServings);
    _servingsOverride = next == base ? null : next;
  }

  /// 手边看用料：点开抽屉，边调份量边看数量。
  void _openIngredients() {
    M3EBottomSheet.show<void>(
      context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) {
          final scheme = Theme.of(c).colorScheme;
          final base = widget.detail.recipe.servings;
          final cur = _shownServings;
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(c).size.height * 0.7,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                    child: Row(
                      children: [
                        Text('食材', style: Theme.of(c).textTheme.titleMedium),
                        const Spacer(),
                        AppIconButton(
                          dense: true,
                          onPressed: cur > kMinServings
                              ? () {
                                  setSheet(() => _bumpServings(-1));
                                  setState(() {});
                                }
                              : null,
                          icon: const Icon(
                            Icons.remove_circle_outline,
                            size: 20,
                          ),
                        ),
                        Text(
                          cur.toString() + ' 人份',
                          style:
                              (cur != base
                                      ? appTypeEmphasized(
                                          M3ETypeRole.labelLarge,
                                        )
                                      : Theme.of(c).textTheme.labelLarge!)
                                  .copyWith(
                                    color: cur != base
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                  ),
                        ),
                        AppIconButton(
                          dense: true,
                          onPressed: cur < kMaxServings
                              ? () {
                                  setSheet(() => _bumpServings(1));
                                  setState(() {});
                                }
                              : null,
                          icon: const Icon(Icons.add_circle_outline, size: 20),
                        ),
                      ],
                    ),
                  ),
                  const M3EDivider(),
                  Flexible(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      children: [
                        for (final g in kIngredientGroups)
                          ...() {
                            final items = widget.detail.ingredients
                                .where((i) => i.grp == g)
                                .toList();
                            if (items.isEmpty) return <Widget>[];
                            return <Widget>[
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: 10,
                                  bottom: 4,
                                ),
                                child: Text(
                                  g,
                                  // 1.9.114：改回灰字小标题，和详情页同名分组一致。
                                  // 这里原来是焦糖 labelLarge，一拉抽屉三个橙色
                                  // 小标题同时出现，和份量 +/- 抢注意力；
                                  // 详情页 1.8.90 就把分组名压成灰了，两页对不上。
                                  style: TextStyle(
                                    fontSize: AppType.label,
                                    height: 1.2,
                                    fontWeight: FontWeight.w500,
                                    letterSpacing: 1.2,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              for (final i in items)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(child: Text(i.name)),
                                      Text(
                                        scaledQtyText(i.qty, i.unit, base, cur),
                                        style: Theme.of(c).textTheme.bodyMedium
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                            ];
                          }(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 1.9.99：常亮改成跟着设置走。以前只在 initState 读一次，做菜中间去设置里
    // 把「常亮」关掉是不生效的（屏幕照样亮着），要退出重进。
    _syncWakelock();
    appSettings.addListener(_syncWakelock);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  /// 屏幕常亮与设置同步：进页面按当前值来，停留期间用户改了也立刻生效。
  void _syncWakelock() {
    if (appSettings.value.keepAwake) {
      WakelockPlus.enable();
    } else {
      WakelockPlus.disable();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appSettings.removeListener(_syncWakelock);
    _ticker?.cancel();
    // 页面关掉就不该再弹「时间到了」，把排给系统的闹钟撤干净
    CookTimerNotify.cancelAll();
    // 这个 wakelock 是本页面要的，页面走了就还回去。
    WakelockPlus.disable();
    _pc.dispose();
    _focus.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed == _foreground) return;
    _foreground = resumed;
    if (resumed) {
      // 回到前台：提醒重新由页面负责，先把后台排的闹钟全撤掉；
      // 后台期间已经到点的（系统通知过了）直接丢掉，不再响一遍。
      CookTimerNotify.cancelAll();
      final expired = _timers.tick(_nowMs);
      _stopTickerIfIdle();
      if (mounted && expired.isNotEmpty) setState(() {});
    } else {
      // 切后台/锁屏：ticker 随时可能被系统冻结，改由系统闹钟接管
      _scheduleBackgroundAlarms();
    }
  }

  /// 把「每个还在走的计时器还剩多久」交给系统，到点由原生发通知。
  void _scheduleBackgroundAlarms() {
    if (!appSettings.value.timerNotify) return;
    final silent =
        !(appSettings.value.timerSound || appSettings.value.timerVibrate);
    for (final step in _timers.steps) {
      final t = _timers.of(step)!;
      if (!t.running) continue;
      final left = t.remainingAt(_nowMs);
      if (left <= 0) continue;
      final text = step < _steps.length ? _steps[step].text.trim() : '';
      CookTimerNotify.schedule(
        id: step,
        seconds: left,
        title: '第 ' + (step + 1).toString() + ' 步时间到',
        body: text.length > 40 ? text.substring(0, 40) : text,
        silent: silent,
      );
    }
  }

  void _ensureTicker() {
    if (_ticker != null) return;
    _ticker = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _onTick(),
    );
  }

  void _stopTickerIfIdle() {
    if (_timers.runningCount > 0) return;
    _ticker?.cancel();
    _ticker = null;
  }

  void _onTick() {
    if (!mounted) return;
    final fired = _timers.tick(_nowMs);
    for (final t in fired) {
      _onTimerDone(t);
    }
    _stopTickerIfIdle();
    if (!mounted) return;
    if (fired.isEmpty) {
      // 平时只让读数重取时间，页面主体不动。
      _tick.value++;
    } else {
      // 到点了：扫光动画的 key、底部按钮的可用态都可能变，这时候才整页重建。
      setState(() {});
    }
  }

  /// 到点了。
  ///
  /// 在前台就响铃/震动/弹提示；在后台时什么都不做——那边由系统通知负责，
  /// 两边都响的话就是双份打扰。
  void _onTimerDone(CookTimer t) {
    if (!_foreground) return;
    final s = appSettings.value;
    if (s.timerVibrate) HapticFeedback.heavyImpact();
    // 1.9.115：Android 上 SystemSound.alert 是空操作，改走原生播闹铃铃声
    if (s.timerSound) CookTimerNotify.playSound();
    if (!mounted) return;
    // 1.8.93：除了响铃震动，给这一步的计时胶囊一次扫光——手上占着、手机在
    // 旁边的时候，屏幕上一道光是唯一能"看见"的提醒。
    setState(() => _dings[t.stepIndex] = (_dings[t.stepIndex] ?? 0) + 1);
    appSnack(
      '第 ' + (t.stepIndex + 1).toString() + ' 步的时间到了',
      context: context,
      duration: const Duration(seconds: 6),
      actionLabel: t.stepIndex == _index ? null : '去看看',
      // 提示条挂在根 Overlay 上，活到别的页面也算正常；
      // 人在别处点「去看看」时这个页面已经销毁了，不能再碰控制器。
      onAction: t.stepIndex == _index
          ? null
          : () {
              if (mounted) _goto(t.stepIndex);
            },
    );
  }

  void _goto(int i) {
    if (!mounted) return;
    if (i < 0 || i >= _steps.length) return;
    _pc.animateToPage(
      i,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  /// 开始/重启某一步的计时（默认当前步）。
  void _startTimer([int? stepIndex]) {
    final i = stepIndex ?? _index;
    if (i < 0 || i >= _steps.length) return;
    final sec = _steps[i].timerSeconds;
    if (sec == null || sec <= 0) return;
    _timers.start(i, sec, _nowMs);
    // 重新开始计时：上一轮的"到点扫光"标记要撤掉，否则那颗胶囊一出现
    // 就带着上一轮的残影扫光。
    _dings.remove(i);
    _ensureTicker();
    // 第一次用到才申请通知权限，别一打开应用就弹框
    CookTimerNotify.ensurePermission();
    setState(() {});
  }

  void _pauseTimer([int? stepIndex]) {
    final i = stepIndex ?? _index;
    _timers.pause(i, _nowMs);
    CookTimerNotify.cancel(i);
    _stopTickerIfIdle();
    setState(() {});
  }

  void _resumeTimer([int? stepIndex]) {
    final i = stepIndex ?? _index;
    _timers.resume(i, _nowMs);
    _ensureTicker();
    setState(() {});
  }

  void _resetTimer([int? stepIndex]) {
    final i = stepIndex ?? _index;
    _timers.reset(i);
    _dings.remove(i);
    CookTimerNotify.cancel(i);
    _stopTickerIfIdle();
    setState(() {});
  }

  void _onKey(KeyEvent e) {
    if (e is! KeyDownEvent) return;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.arrowRight) {
      _goto(_index + 1);
    } else if (k == LogicalKeyboardKey.arrowUp ||
        k == LogicalKeyboardKey.arrowLeft) {
      _goto(_index - 1);
    } else if (k == LogicalKeyboardKey.space) {
      final t = _timers.of(_index);
      if (t == null) {
        _startTimer();
      } else if (t.running) {
        _pauseTimer();
      } else {
        _resumeTimer();
      }
    } else if (k == LogicalKeyboardKey.escape) {
      _finish();
    }
  }

  Future<void> _finish() async {
    _ticker?.cancel();
    _ticker = null;
    _timers.clear();
    CookTimerNotify.cancelAll();
    final result = await showAppDialog<({int? rating, String? note})>(
      context: context,
      builder: (c) => _RateDialog(recipeName: widget.detail.recipe.name),
    );
    if (!mounted) return;
    if (result != null) {
      appDb.markCooked(widget.detail.recipe.id, result.rating, result.note);
    }
    Navigator.of(context).pop();
  }

  /// 其它步骤还在计时时的一条横条，点一下直接跳到那一步。
  ///
  /// 没有它的话，翻到下一步就看不见汤还在炖，回头容易忘；这也是「多步同时
  /// 计时」能用起来的前提。
  Widget _otherTimersBar(BuildContext context) {
    final others = _timers.steps.where((s) => s != _index).toList();
    if (others.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    // 只有这里的「还剩几分几秒」随时间变，横条自己重画就够。
    return ValueListenableBuilder<int>(
      valueListenable: _tick,
      builder: (context, _, __) => SizedBox(
        height: 42,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          children: [
            for (final s in others)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: AppAssistChip(
                  leading: Icon(
                    _timers.of(s)!.running
                        ? Icons.timer_outlined
                        : Icons.pause_circle_outline,
                    size: 16,
                    // 1.8.91：这排是"别的步骤还在计时"的提示条，属于背景信息，
                    // 不上焦糖——整页的强调色只留给进度条和正在跑的那颗计时胶囊。
                    color: scheme.onSurfaceVariant,
                  ),
                  label: Text(
                    '第 ' +
                        (s + 1).toString() +
                        ' 步 ' +
                        _fmt(_timers.of(s)!.remainingAt(_nowMs)),
                  ),
                  onPressed: () => _goto(s),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _fmt(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return m.toString().padLeft(2, '0') + ':' + s.toString().padLeft(2, '0');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 没有步骤时不能直接 _steps[_index]：详情页的按钮已经禁用了，但导入的
    // 空菜谱、或者进行中把步骤删光，都可能走到这里。给一个可读的退路。
    if (_steps.isEmpty) {
      return Scaffold(
        appBar: appTopBar(context, title: widget.detail.recipe.name),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.menu_book_outlined, size: 48, color: scheme.outline),
                const SizedBox(height: 12),
                const Text('这道菜还没有步骤'),
                const SizedBox(height: 12),
                AppFilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('返回'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    // 1.8.91（框架 P3）：烹饪模式改成"全屏一张纸"。
    // 原来这里是带标题栏的普通页面——做菜时手里有油，视线离屏幕半米，
    // 标题栏、进度条、计时卡、底部按钮四层东西挤在一起，最该大的步骤正文
    // 反倒只有一行 headlineSmall。现在只留：一行「3 / 12」+ 2px 进度条 +
    // 一句 28 号大字 + 两个胶囊。
    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        bottom: false,
        child: KeyboardListener(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Column(
            children: [
              _topBar(context),
              // 2px 焦糖进度：整页唯一的强调色，也是唯一"知道走到哪"的信号。
              AppProgress.linear(
                value: (_index + 1) / _steps.length,
                height: 2,
                trackColor: scheme.surfaceContainerHighest,
              ),
              _otherTimersBar(context),
              Expanded(
                child: PageView.builder(
                  controller: _pc,
                  onPageChanged: (i) {
                    // 只切当前步骤，不动任何计时器：
                    // 汤在炖着、过来看下一步，计时不能因此断掉。
                    setState(() => _index = i);
                  },
                  itemCount: _steps.length,
                  itemBuilder: (c, i) => _stepPage(c, i),
                ),
              ),
              _bottomBar(context),
              if (Platform.isWindows || Platform.isMacOS || Platform.isLinux)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '↑↓ 或 ←→ 翻步 · 空格 计时 · Esc 结束',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 顶部：退出 / 「3/12」/ 看食材。
  ///
  /// 不放标题：做菜时你已经知道在做哪道菜，标题占地不如让给正文。
  Widget _topBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      child: Row(
        children: [
          AppIconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close),
            tooltip: '退出烹饪',
          ),
          Expanded(
            child: Center(
              child: Text(
                // 1.9.82：全站分数一个写法，不带空格。
                (_index + 1).toString() + '/' + _steps.length.toString(),
                style: TextStyle(
                  fontSize: AppType.label,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 1.4,
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          AppIconButton(
            onPressed: _openIngredients,
            icon: const Icon(Icons.egg_alt_outlined),
            tooltip: '看食材',
          ),
        ],
      ),
    );
  }

  /// 一步一屏：说明文字按阶梯取字号，计时胶囊就嵌在这一步里。
  Widget _stepPage(BuildContext context, int i) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // 1.9.56：正文和计时胶囊必须挤进第一屏。
    // 以前正文固定 28 号，长步骤（尤其用户把字号调到 135%）会把计时胶囊顶到
    // 折叠线以下——做菜时最该按的那颗药丸得先滚一下才看得见。现在按字数退档，
    // 退到最小一档还排不下才回到滚动（那时确实字太多了）。
    final textScale = MediaQuery.textScalerOf(context).scale(28) / 28;
    final hasImage = _steps[i].imagePath != null;
    final hasTimer = (_steps[i].timerSeconds ?? 0) > 0 || _timers.of(i) != null;
    // 1.8.96：当前这一页背后一盏暖光池。烹饪时一屏只该有一个焦点，这层光
    // 替掉了"再加描边/徽标"那种更吵的强调方式。切页时 190ms 淡入淡出，
    // 翻走的页面自动灭掉；系统开了"减少动态效果"就立刻切换。
    final glowing = i == _index;
    return LayoutBuilder(
      builder: (c, box) {
        final textWidth = (box.maxWidth - 48).clamp(1.0, double.infinity);
        final fontSize = stepFontSizeFor(
          text: _steps[i].text,
          width: textWidth,
          height: box.maxHeight,
          textScale: textScale,
          reservedHeight:
              kStepPaddingReserve +
              (hasTimer ? kStepTimerReserve : 0) +
              (hasImage
                  ? stepImageReserve(width: textWidth, height: box.maxHeight)
                  : 0),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: glowing ? 1 : 0,
                duration: AppMotion.enabled(context)
                    ? AppMotion.state
                    : Duration.zero,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, 0.02),
                      radius: 0.95,
                      colors: [
                        scheme.primary.withValues(alpha: dark ? 0.14 : 0.10),
                        scheme.primary.withValues(alpha: 0),
                      ],
                      stops: const [0, 0.78],
                    ),
                  ),
                ),
              ),
            ),
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
              child: ConstrainedBox(
                // 文字短的时候整块垂直居中（中段不留大片空白），长的时候从顶上往下排。
                constraints: BoxConstraints(
                  minHeight: (box.maxHeight - 48).clamp(0, double.infinity),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_steps[i].imagePath != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: GestureDetector(
                          onTap: () => showPhotoViewer(
                            context,
                            imageFullPath(_steps[i].imagePath!),
                            caption: '第 ' + (i + 1).toString() + ' 步',
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.file(
                              imageFile(_steps[i].imagePath!),
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                    Text(
                      _steps[i].text,
                      style: TextStyle(
                        fontSize: fontSize,
                        height: kStepLineHeight,
                        fontWeight: FontWeight.w400,
                        letterSpacing: -0.2,
                        color: scheme.onSurface,
                      ),
                    ),
                    // 计时胶囊嵌在步骤里：设了时长的步骤才出现，翻到哪步就在哪步操作。
                    _timerPill(context, i),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 到点之后给这颗胶囊包一层一次性扫光（1.8.93）。
  ///
  /// 必须包在「胶囊本体」这一层，不能包在 [_timerPill] 外面：那一层还带 28px
  /// 上边距，光带会顺着边距多出一截方肩（实机验过，见 1.8.93）。key 带轮次，
  /// 重新计时再响一次才会重播。
  Widget _withDing(int i, Widget child) {
    final n = _dings[i] ?? 0;
    if (n == 0) return child;
    return SweepHighlight(
      key: ValueKey('ding-' + i.toString() + '-' + n.toString()),
      radius: AppRadius.pill,
      child: child,
    );
  }

  /// 计时胶囊：一颗药丸，整块可点（开始 / 暂停 / 继续），右侧小图标重置。
  ///
  /// 原来是一张横贯整屏的卡片，带「计时」「暂停」「重置」三个按钮——
  /// 做菜时手上有油，按钮越多越难按。现在整颗胶囊就是一个开关，
  /// 只有"重置"留成小图标。
  Widget _timerPill(BuildContext context, int i) {
    final scheme = Theme.of(context).colorScheme;
    final preset = _steps[i].timerSeconds;
    final t = _timers.of(i);
    if (t == null && (preset == null || preset <= 0)) {
      return const SizedBox.shrink();
    }
    void toggle() {
      final cur = _timers.of(i);
      if (cur == null) {
        _startTimer(i);
      } else if (cur.running) {
        _pauseTimer(i);
      } else {
        _resumeTimer(i);
      }
    }

    // 整颗胶囊随时间变：读数、边框色（跑起来才上焦糖）、状态字。让这一颗
    // 自己订阅 ticker，页面主体和步骤正文都不跟着动。
    return ValueListenableBuilder<int>(
      valueListenable: _tick,
      builder: (context, _, __) {
        final liveRunning = _timers.of(i)?.running ?? false;
        final liveShown = t == null ? preset! : t.remainingAt(_nowMs);
        final liveExpired = t != null && liveShown <= 0;
        return Padding(
          padding: const EdgeInsets.only(top: 28),
          child: _withDing(
            i,
            PressScale(
              scale: AppMotion.pressScale,
              child: AppTappable(
                onTap: toggle,
                borderRadius: BorderRadius.circular(AppRadius.pill),
                // 1.9.114：以前传 `semanticLabel: '计时 ' + _fmt(...)`，胶囊里又排了
                // 一遍读数 → 念成「计时 03:00 / 03:00 / 开始计时」。不传 label，
                // 让「03:00 开始计时」自己合成一句。
                semanticButton: true,
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: liveRunning
                          ? scheme.primary
                          : scheme.outlineVariant,
                      width: liveRunning ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 20,
                        color: liveRunning
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _fmt(liveShown),
                        style: TextStyle(
                          fontSize: AppType.timer,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                          color: scheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        liveExpired
                            ? '时间到'
                            : (t == null
                                  ? '开始计时'
                                  : (liveRunning ? '暂停' : '继续')),
                        style: TextStyle(
                          fontSize: AppType.caption,
                          height: 1.2,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (t != null) ...[
                        const SizedBox(width: 6),
                        // 1.9.100：原来是裸 GestureDetector + 4dp padding（点击区
                        // 只有 26dp）。换成 AppTappable 补按下反馈，padding 抬到 8
                        // 让手指更好瞄准；读屏也能报出这是个按钮。
                        AppTappable(
                          onTap: () => _resetTimer(i),
                          borderRadius: BorderRadius.circular(20),
                          semanticLabel: '重置第 ' + (i + 1).toString() + ' 步的计时',
                          semanticButton: true,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              Icons.restart_alt,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 底部只有两个胶囊：上一步 / 下一步（最后一步是「做完了」）。
  ///
  /// 1.9.42：两个按钮都在 Expanded 里，但 Row 默认只按各自内容排版，描边按钮
  /// 和实底按钮的内边距不同，135% 字号下会差 2dp。套 IntrinsicHeight + stretch
  /// 让矮的那个被拉齐，而不是去调某个按钮的 padding（调完换个字号又对不上）。
  Widget _bottomBar(BuildContext context) {
    // 1.9.125：默认浮成一枚胶囊（`floatActionBar`，外观页可关）。
    //
    // 这里只换"外观"，不改成 Stack 叠在正文上：做菜时一屏一步、正文不滚动，
    // 一叠上去 28 号大字就会被自己盖住。真正需要叠的是详情页那种长列表。
    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: AppOutlinedButton.icon(
              onPressed: _index == 0 ? null : () => _goto(_index - 1),
              icon: const Icon(Icons.chevron_left),
              label: const Text('上一步'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: _index == _steps.length - 1
                ? AppFilledButton.icon(
                    onPressed: _finish,
                    icon: const Icon(Icons.check),
                    label: const Text('做完了'),
                  )
                : AppFilledButton.icon(
                    onPressed: () => _goto(_index + 1),
                    icon: const Icon(Icons.chevron_right),
                    label: const Text('下一步'),
                  ),
          ),
        ],
      ),
    );

    if (!floatingActionBarOf(context)) {
      return SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: row,
      );
    }
    return AppFloatingActionBar(child: row);
  }
}

class _RateDialog extends StatefulWidget {
  const _RateDialog({required this.recipeName});
  final String recipeName;

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  int _rating = 0;
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppAlertDialog(
      title: Text('这次做得怎么样？'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                // 1.9.112：五颗星原来完全没有语义——AppIconButton 不传
                // tooltip 就不出节点，读屏只能听到「这次做得怎么样？」+
                // 「跳过」「记录」，中间那排星是点不出来的空白。
                // 这里补「N 分」+ 按钮 + 选中态；excludeSemantics 会把
                // 图标自己的空节点吃掉，动作改由本节点提供。
                Semantics(
                  label: i.toString() + ' 分',
                  button: true,
                  selected: i == _rating,
                  onTap: () => setState(() => _rating = i),
                  excludeSemantics: true,
                  child: AppIconButton(
                    onPressed: () => setState(() => _rating = i),
                    icon: Icon(
                      i <= _rating
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: Theme.of(context).colorScheme.primary,
                      size: 30,
                    ),
                  ),
                ),
            ],
          ),
          AppTextField(
            controller: _noteCtrl,
            maxLines: 2,
            hint: '下次改进一句话（可不填）',
          ),
        ],
      ),
      actions: [
        AppTextButton(
          // 跳过 = 这次不评价：记一次「做过」，但不写分数，
          // 否则 0 分会被当成有效评分算进平均分。
          onPressed: () => Navigator.pop<({int? rating, String? note})>(
            context,
            (rating: null, note: null),
          ),
          child: const Text('跳过'),
        ),
        AppFilledButton(
          onPressed: () =>
              Navigator.pop<({int? rating, String? note})>(context, (
                rating: _rating == 0 ? null : _rating,
                note: _noteCtrl.text.trim().isEmpty
                    ? null
                    : _noteCtrl.text.trim(),
              )),
          child: const Text('记录'),
        ),
      ],
    );
  }
}
