import 'package:lpinyin/lpinyin.dart';

/// 生成可检索键：拼音首字母 + 全拼 + 原文小写（离线，无网络）。
///
/// 三段用 `|` 隔开，查询侧按子串匹配（`LIKE '%q%'` / `contains`），
/// 三种输入都能命中同一条：
///
/// ```
/// fqnnt                 首字母
/// fanqieniunantang      全拼
/// 番茄牛腩汤              原文
/// ```
///
/// 1.9.111：以前只有首字母，但搜索框的提示写的是「搜菜名、拼音、标签、用料」。
/// 用户按提示敲 `fanqie` 一条都搜不到，第一反应是搜索坏了——提示和实现对不上，
/// 比功能少一点更糟。全拼补上之后，输入 `fanqie`、`fqnnt`、`番茄` 是同一个结果。
String searchKey(String input) {
  final raw = input.trim().toLowerCase();
  if (raw.isEmpty) return '';
  try {
    final initials = PinyinHelper.getShortPinyin(input).toLowerCase();
    final full = PinyinHelper.getPinyinE(
      input,
      separator: '',
      defPinyin: '',
      format: PinyinFormat.WITHOUT_TONE,
    ).toLowerCase();
    // 用 Set 去重：纯英文名三段会撞成同一个（`pizza|pizza|pizza`），
    // 写一遍就够，反正匹配是按子串。
    return <String>{
      if (initials.isNotEmpty) initials,
      if (full.isNotEmpty) full,
      raw,
    }.join('|');
  } catch (_) {
    return '|$raw';
  }
}
