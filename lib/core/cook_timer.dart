/// 步骤计时器：一次做菜里可以同时跑好几个（炖着汤，同时在炒菜）。
///
/// 这里只放纯逻辑，不碰 UI、不碰平台通道，方便直接写单元测试。
///
/// 关键点：存的是「截止时间戳」，剩余秒数每次现算，而不是每秒把剩余减一。
/// 应用被系统挂起、锁屏、切后台再回来都不会漂；也不会因为漏掉一次回调就
/// 从此差一秒一直差下去。
class CookTimer {
  CookTimer({
    required this.stepIndex,
    required this.totalSeconds,
    this.deadlineMs,
    required this.remainingSeconds,
  });

  /// 对应步骤的下标（0 起）。
  final int stepIndex;

  /// 这一计时器一共多长时间。
  final int totalSeconds;

  /// 正在走时的结束时刻（毫秒时间戳）；暂停时为 null。
  final int? deadlineMs;

  /// 暂停时剩下的秒数。正在走时以 [deadlineMs] 为准，这里只是上次暂停的值。
  final int remainingSeconds;

  bool get running => deadlineMs != null;

  /// 现在还剩几秒，0 表示已到点。
  ///
  /// 向上取整：还剩 0.4 秒时显示 1 秒，不会提前跳到「到点」。
  int remainingAt(int nowMs) {
    final d = deadlineMs;
    if (d == null) return remainingSeconds;
    final left = ((d - nowMs) / 1000).ceil();
    return left <= 0 ? 0 : left;
  }

  CookTimer _copy({int? deadlineMs, bool clearDeadline = false, int? remainingSeconds}) {
    return CookTimer(
      stepIndex: stepIndex,
      totalSeconds: totalSeconds,
      deadlineMs: clearDeadline ? null : (deadlineMs ?? this.deadlineMs),
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    );
  }
}

/// 一道菜里的全部计时器，按步骤下标存。
class CookTimerSet {
  final Map<int, CookTimer> _byStep = {};

  CookTimer? of(int stepIndex) => _byStep[stepIndex];

  bool get isEmpty => _byStep.isEmpty;

  /// 正在走的个数（暂停的不算）。
  int get runningCount => _byStep.values.where((t) => t.running).length;

  /// 有计时器的步骤，升序。
  List<int> get steps => _byStep.keys.toList()..sort();

  /// 从 [nowMs] 开始计 [seconds] 秒。同一步重复调用等于重新计时。
  void start(int stepIndex, int seconds, int nowMs) {
    if (seconds <= 0) return;
    _byStep[stepIndex] = CookTimer(
      stepIndex: stepIndex,
      totalSeconds: seconds,
      deadlineMs: nowMs + seconds * 1000,
      remainingSeconds: seconds,
    );
  }

  /// 暂停：把「还剩多少」定住，之后不管过多久都不变。
  void pause(int stepIndex, int nowMs) {
    final t = _byStep[stepIndex];
    if (t == null || !t.running) return;
    _byStep[stepIndex] = t._copy(
      clearDeadline: true,
      remainingSeconds: t.remainingAt(nowMs),
    );
  }

  /// 继续：从剩下的秒数重新起算，暂停期间那段时长不算进去。
  void resume(int stepIndex, int nowMs) {
    final t = _byStep[stepIndex];
    if (t == null || t.running) return;
    if (t.remainingSeconds <= 0) return;
    _byStep[stepIndex] = t._copy(
      deadlineMs: nowMs + t.remainingSeconds * 1000,
    );
  }

  /// 撤掉这一步的计时器（重置和「到点后关掉」都是这个）。
  void reset(int stepIndex) => _byStep.remove(stepIndex);

  void clear() => _byStep.clear();

  /// 走一次时钟：到点的计时器取出来返回，并从集合里删掉。
  ///
  /// 每个计时器只会被返回一次——删掉之后下一次 tick 就找不到它了，
  /// 所以「到点提醒」不会重复响。暂停中的不会被当成到点。
  List<CookTimer> tick(int nowMs) {
    final done = <CookTimer>[];
    for (final entry in _byStep.entries.toList()) {
      final t = entry.value;
      if (!t.running) continue;
      if (t.remainingAt(nowMs) > 0) continue;
      if (!identical(_byStep[entry.key], t)) continue;
      done.add(t);
      _byStep.remove(entry.key);
    }
    return done;
  }
}
