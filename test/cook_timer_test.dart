import 'package:flutter_test/flutter_test.dart';
import 'package:recipe_book/core/cook_timer.dart';

/// 计时器的核心诉求只有三条：
/// 1. 不漂——被打断、切后台、锁屏回来，剩余时间还是对的；
/// 2. 各步独立——炖汤的计时不能因为去看下一步就没了；
/// 3. 到点只提醒一次。
void main() {
  const t0 = 1700000000000;

  test('剩余时间按截止时刻现算，中间漏掉若干次回调也不会累积误差', () {
    final s = CookTimerSet();
    s.start(0, 60, t0);

    expect(s.of(0)!.remainingAt(t0), 60);
    // 一次跳过 15 秒（相当于应用被挂起、ticker 一次都没跑）
    expect(s.of(0)!.remainingAt(t0 + 15000), 45);
    // 再跳 44.2 秒：向上取整，还是 1 秒，不会提前显示「到点」
    expect(s.of(0)!.remainingAt(t0 + 59200), 1);
    // 正好到点
    expect(s.of(0)!.remainingAt(t0 + 60000), 0);
  });

  test('暂停后剩余时间冻住，放多久都不变', () {
    final s = CookTimerSet();
    s.start(0, 60, t0);
    s.pause(0, t0 + 20000);

    expect(s.of(0)!.running, isFalse);
    expect(s.of(0)!.remainingAt(t0 + 20000), 40);
    expect(s.of(0)!.remainingAt(t0 + 3600000), 40,
        reason: '暂停期间的时间不能算进倒计时');
  });

  test('继续是从剩下的秒数重新起算，不是把暂停那段补回来', () {
    final s = CookTimerSet();
    s.start(0, 60, t0);
    s.pause(0, t0 + 20000);
    s.resume(0, t0 + 500000);

    expect(s.of(0)!.running, isTrue);
    expect(s.of(0)!.remainingAt(t0 + 500000), 40);
    expect(s.of(0)!.remainingAt(t0 + 510000), 30);
  });

  test('到点只返回一次，之后集合里就没有它了', () {
    final s = CookTimerSet();
    s.start(0, 10, t0);

    expect(s.tick(t0 + 9000), isEmpty);
    final first = s.tick(t0 + 10000);
    expect(first.map((t) => t.stepIndex), [0]);
    expect(s.tick(t0 + 11000), isEmpty, reason: '不能重复提醒');
    expect(s.isEmpty, isTrue);
  });

  test('多步同时计时，暂停和重置只影响自己那一步', () {
    final s = CookTimerSet();
    s.start(0, 60, t0);
    s.start(2, 30, t0);
    expect(s.runningCount, 2);

    s.pause(0, t0 + 10000);
    expect(s.steps, [0, 2]);
    expect(s.runningCount, 1);

    s.reset(2);
    expect(s.steps, [0]);
    expect(s.of(0)!.remainingAt(t0 + 20000), 50,
        reason: '第 3 步被重置不能动到第 1 步的剩余时间');
  });

  test('同一步重复点开始等于重新计时', () {
    final s = CookTimerSet();
    s.start(0, 60, t0);
    s.start(0, 30, t0 + 30000);

    expect(s.of(0)!.totalSeconds, 30);
    expect(s.of(0)!.remainingAt(t0 + 30000), 30);
  });

  test('暂停中的计时器不会被当成到点', () {
    final s = CookTimerSet();
    s.start(0, 10, t0);
    s.pause(0, t0 + 2000);

    expect(s.tick(t0 + 600000), isEmpty);
    expect(s.of(0)!.remainingAt(t0 + 600000), 8);
  });

  test('时长为 0 或负数不建计时器', () {
    final s = CookTimerSet();
    s.start(0, 0, t0);
    s.start(1, -5, t0);
    expect(s.isEmpty, isTrue);
  });
}
