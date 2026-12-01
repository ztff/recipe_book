import '../../data/db.dart';

/// 「今天吃什么」的候选队列（1.9.55）。
///
/// 1.9.1 起这张卡只推一道菜，规矩是"今天做过的 → 最久没做的 → 评分最高的"。
/// 问题在于它只给一个答案：刷到今天不想吃的东西，用户没有退路，要么去吃，
/// 要么自己滚到列表里挑——那就等于这张卡没起作用。
///
/// 所以把它从"一道菜"改成"一条队列"：第一条没变（规则不动，用户已经记住了
/// 这个脾气），后面几条按同一套优先级排下来。界面只显示队首，「换一个」
/// 就是往下走一步。
///
/// 抽成纯函数是为了能测：排序和文案都不依赖界面、不依赖时钟以外的输入。
class TodayPick {
  const TodayPick({required this.recipe, required this.reason});

  final RecipeRow recipe;

  /// 一句话理由：「12 天没做了 · 25 分钟」/「还没做过」/「今天做过」。
  final String reason;
}

/// 按优先级排好的候选队列。
///
/// 顺序：
/// 1. **今天做过的**——已经开过火，别再劝人做第二道；
/// 2. **最久没做过的**（有做过记录里最旧的那道）——这本菜谱最容易"存了就忘"；
/// 3. **从没做过的**按评分从高到低；
/// 4. 其余按 id 倒序（新的在前），保证同分时也是稳定顺序。
///
/// 第 2、3 步在"有做过记录"和"一道都没做过"两种库里各自排第一，和 1.9.1
/// 的取法完全一致：原规则只是这条队列的队首，不是另一套规则。
List<RecipeRow> todayQueue(List<RecipeRow> all, {DateTime? clock}) {
  final cookedToday = <RecipeRow>[];
  final cookedBefore = <RecipeRow>[];
  final never = <RecipeRow>[];
  final now = clock ?? DateTime.now();
  for (final r in all) {
    final d = r.lastCookedAt;
    if (d == null) {
      never.add(r);
    } else if (d.year == now.year && d.month == now.month && d.day == now.day) {
      cookedToday.add(r);
    } else {
      cookedBefore.add(r);
    }
  }
  cookedBefore.sort((a, b) => a.lastCookedAt!.compareTo(b.lastCookedAt!));
  // 今天做过的那几道之间也要有稳定顺序：理由文案完全一样（都是"今天做过"），
  // 不排就等于按库里的返回顺序随机——连按两次「换一个」看到的顺序会随
  // 数据刷新而变。按"最近刚做的在前"，和下面那条"最久没做的在前"正好反向。
  cookedToday.sort((a, b) => b.lastCookedAt!.compareTo(a.lastCookedAt!));
  never.sort((a, b) {
    final byRating = (b.lastRating ?? 0).compareTo(a.lastRating ?? 0);
    return byRating != 0 ? byRating : b.id.compareTo(a.id);
  });
  return [...cookedToday, ...cookedBefore, ...never];
}

/// 队首那道菜的理由文案。三餐都写"多久没做"，因为这句话是这张卡存在的
/// 理由的一半——另一半是菜名。
String todayReason(RecipeRow r, {DateTime? clock}) {
  final now = clock ?? DateTime.now();
  final d = r.lastCookedAt;
  final minutes = r.minutes.toString() + ' 分钟';
  if (d == null) return '还没做过 · ' + minutes;
  if (d.year == now.year && d.month == now.month && d.day == now.day) {
    return '今天做过 · 用了 ' + minutes;
  }
  final days = now.difference(d).inDays;
  // 0 天不能写「0 天没做了」——那是句病句。刚做过就说"最近"。
  final when = days <= 0
      ? '最近做过'
      : (days == 1 ? '昨天做过' : days.toString() + ' 天没做了');
  return when + ' · ' + minutes;
}

/// 队列里第一道没被跳过的；全被跳过就返回 null，由调用方决定是清空重来
/// 还是干脆不显示这张卡。
RecipeRow? nextInQueue(List<RecipeRow> queue, Set<int> skipped) {
  for (final r in queue) {
    if (!skipped.contains(r.id)) return r;
  }
  return null;
}
