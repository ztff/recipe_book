import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/app_settings.dart';
import '../../core/constants.dart';
import '../../core/cook_notify.dart';
import '../../core/cook_timer.dart';
import '../../core/paths.dart';
import '../../core/servings_scale.dart';
import '../../widgets/photo_viewer.dart';
import '../../data/db.dart';
import '../../main.dart';
import '../../widgets/app_buttons.dart';

class CookModePage extends StatefulWidget {
  const CookModePage({super.key, required this.detail});

  final RecipeDetail detail;

  @override
  State<CookModePage> createState() => _CookModePageState();
}

class _CookModePageState extends State<CookModePage> with WidgetsBindingObserver {
  final _pc = PageController();
  final _focus = FocusNode();
  int _index = 0;

  /// 每个步骤一个计时器，可以同时在跑好几个：
  /// 炖汤的 40 分钟开着，翻到下一步炒菜再开一个 2 分钟，互不打断。
  final CookTimerSet _timers = CookTimerSet();

  /// 只用一个 ticker 驱动所有计时器，50 毫秒粒度只影响「到点」的判定精度，
  /// 剩余时间本身是从截止时间戳现算的，不会因为 tick 间隔累积误差。
  Timer? _ticker;

  /// 应用是不是在前台。切到后台后到点提醒交给系统通知，
  /// 这里就不再响铃震动，免得到点响两遍。
  bool _foreground = true;

  List<StepRow> get _steps => widget.detail.steps;

  /// 做菜时的份量。null 表示按菜谱原始份量。退出就丢，不改配方。
  int? _servingsOverride;

  int get _shownServings =>
      _servingsOverride ?? widget.detail.recipe.servings;

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;

  void _bumpServings(int delta) {
    final base = widget.detail.recipe.servings;
    final next = (_shownServings + delta).clamp(kMinServings, kMaxServings);
    _servingsOverride = next == base ? null : next;
  }

  /// 手边看用料：点开抽屉，边调份量边看数量。
  void _openIngredients() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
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
                        Text('食材',
                            style: Theme.of(c).textTheme.titleMedium),
                        const Spacer(),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: cur > kMinServings
                              ? () {
                                  setSheet(() => _bumpServings(-1));
                                  setState(() {});
                                }
                              : null,
                          icon: const Icon(Icons.remove_circle_outline),
                          iconSize: 20,
                        ),
                        Text(
                          cur.toString() + ' 人份',
                          style: Theme.of(c).textTheme.labelLarge?.copyWith(
                                color: cur != base
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                                fontWeight:
                                    cur != base ? FontWeight.w600 : null,
                              ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: cur < kMaxServings
                              ? () {
                                  setSheet(() => _bumpServings(1));
                                  setState(() {});
                                }
                              : null,
                          icon: const Icon(Icons.add_circle_outline),
                          iconSize: 20,
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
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
                                padding:
                                    const EdgeInsets.only(top: 10, bottom: 4),
                                child: Text(g,
                                    style: Theme.of(c)
                                        .textTheme
                                        .labelLarge
                                        ?.copyWith(color: scheme.primary)),
                              ),
                              for (final i in items)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 3),
                                  child: Row(
                                    children: [
                                      Expanded(child: Text(i.name)),
                                      Text(
                                        scaledQtyText(
                                            i.qty, i.unit, base, cur),
                                        style: Theme.of(c)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                                color: scheme
                                                    .onSurfaceVariant),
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
    if (appSettings.value.keepAwake) WakelockPlus.enable();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    // 页面关掉就不该再弹「时间到了」，把排给系统的闹钟撤干净
    CookTimerNotify.cancelAll();
    WakelockPlus.disable();
    _pc.dispose();
    _focus.dispose();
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
    final silent = !(appSettings.value.timerSound || appSettings.value.timerVibrate);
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
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => _onTick());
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
    if (mounted) setState(() {});
  }

  /// 到点了。
  ///
  /// 在前台就响铃/震动/弹提示；在后台时什么都不做——那边由系统通知负责，
  /// 两边都响的话就是双份打扰。
  void _onTimerDone(CookTimer t) {
    if (!_foreground) return;
    final s = appSettings.value;
    if (s.timerVibrate) HapticFeedback.heavyImpact();
    if (s.timerSound) SystemSound.play(SystemSoundType.alert);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('第 ' + (t.stepIndex + 1).toString() + ' 步的时间到了'),
        duration: const Duration(seconds: 6),
        action: t.stepIndex == _index
            ? null
            : SnackBarAction(
                label: '去看看',
                // 提示条会跟着全局 ScaffoldMessenger 活到别的页面去，
                // 人在别处点「去看看」时这个页面已经销毁了，不能再碰控制器。
                onPressed: () {
                  if (mounted) _goto(t.stepIndex);
                },
              ),
      ),
    );
  }

  void _goto(int i) {
    if (!mounted) return;
    if (i < 0 || i >= _steps.length) return;
    _pc.animateToPage(i,
        duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  /// 开始/重启某一步的计时（默认当前步）。
  void _startTimer([int? stepIndex]) {
    final i = stepIndex ?? _index;
    if (i < 0 || i >= _steps.length) return;
    final sec = _steps[i].timerSeconds;
    if (sec == null || sec <= 0) return;
    _timers.start(i, sec, _nowMs);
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
    CookTimerNotify.cancel(i);
    _stopTickerIfIdle();
    setState(() {});
  }

  void _onKey(KeyEvent e) {
    if (e is! KeyDownEvent) return;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowRight) {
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
    final result = await showDialog<({int? rating, String? note})>(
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
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        children: [
          for (final s in others)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                avatar: Icon(
                  _timers.of(s)!.running
                      ? Icons.timer_outlined
                      : Icons.pause_circle_outline,
                  size: 16,
                  color: scheme.primary,
                ),
                label: Text('第 ' +
                    (s + 1).toString() +
                    ' 步 ' +
                    _fmt(_timers.of(s)!.remainingAt(_nowMs))),
                onPressed: () => _goto(s),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
    );
  }

  /// 当前步骤的计时条。
  ///
  /// 三种状态：没开始（显示这一步预设的时长）、在走（显示剩余，可暂停）、
  /// 暂停中（显示剩余，可继续）；任何状态都能重置回预设值。
  Widget _timerPanel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final preset = _steps[_index].timerSeconds;
    final t = _timers.of(_index);
    if (t == null && (preset == null || preset <= 0)) {
      return const SizedBox.shrink();
    }
    final running = t?.running ?? false;
    final shown = t == null ? preset! : t.remainingAt(_nowMs);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, color: scheme.onPrimaryContainer),
          const SizedBox(width: 10),
          Text(
            _fmt(shown),
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: scheme.onPrimaryContainer,
            ),
          ),
          if (t != null && !running)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                '已暂停',
                style: TextStyle(fontSize: 12, color: scheme.onPrimaryContainer),
              ),
            ),
          const Spacer(),
          if (t == null)
            FilledButton.tonalIcon(
              onPressed: () => _startTimer(),
              icon: const Icon(Icons.play_arrow),
              label: const Text('计时'),
            )
          else if (running)
            FilledButton.tonalIcon(
              onPressed: () => _pauseTimer(),
              icon: const Icon(Icons.pause),
              label: const Text('暂停'),
            )
          else
            FilledButton.tonalIcon(
              onPressed: () => _resumeTimer(),
              icon: const Icon(Icons.play_arrow),
              label: const Text('继续'),
            ),
          const SizedBox(width: 6),
          IconButton(
            onPressed: t == null ? null : () => _resetTimer(),
            icon: const Icon(Icons.restart_alt),
            tooltip: '重置',
          ),
        ],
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
        appBar: AppBar(title: Text(widget.detail.recipe.name)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.menu_book_outlined,
                    size: 48, color: scheme.outline),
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
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.detail.recipe.name),
        actions: [
          IconButton(
            onPressed: _openIngredients,
            icon: const Icon(Icons.egg_alt_outlined),
            tooltip: '看食材',
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text((_index + 1).toString() + ' / ' + _steps.length.toString()),
            ),
          ),
        ],
      ),
      body: KeyboardListener(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Column(
          children: [
            LinearProgressIndicator(
              value: (_index + 1) / _steps.length,
              minHeight: 4,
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
                itemBuilder: (c, i) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('第 ' + (i + 1).toString() + ' 步',
                            style: TextStyle(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 14),
                        if (_steps[i].imagePath != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: GestureDetector(
                              onTap: () => showPhotoViewer(
                                context,
                                imageFullPath(_steps[i].imagePath!),
                                caption: '第 ' + (i + 1).toString() + ' 步',
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Image.file(
                                  File(imageFullPath(_steps[i].imagePath!)),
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
                          style: const TextStyle(fontSize: 26, height: 1.55),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            _timerPanel(context),
            SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: AppOutlinedButton.icon(
                      onPressed: _index == 0 ? null : () => _goto(_index - 1),
                      icon: const Icon(Icons.chevron_left),
                      label: const Text('上一步'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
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
            ),
            if (Platform.isWindows || Platform.isMacOS || Platform.isLinux)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '↑↓ 或 ←→ 翻步 · 空格 计时 · Esc 结束',
                  style: TextStyle(fontSize: 11, color: scheme.outline),
                ),
              ),
          ],
        ),
      ),
    );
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
    return AlertDialog(
      title: Text('这次做得怎么样？'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  onPressed: () => setState(() => _rating = i),
                  icon: Icon(
                    i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: Theme.of(context).colorScheme.primary,
                    size: 30,
                  ),
                ),
            ],
          ),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: '下次改进一句话（可不填）',
            ),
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
          onPressed: () => Navigator.pop<({int? rating, String? note})>(
            context,
            (
              rating: _rating == 0 ? null : _rating,
              note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim()
            ),
          ),
          child: const Text('记录'),
        ),
      ],
    );
  }
}
