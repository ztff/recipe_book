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

/// 排序键：不带声调的全拼，小写。
///
/// 1.9.124（批二 U05）：识别规则页原来靠 SQL 的 `ORDER BY name` 排，
/// 而 SQLite 对中文是按 UTF-8 码点排的——「冰 51B0 / 冷 51B7 / 凉 51C9 /
/// 开 5F00 / 水 6C34 / 清 6E05 / 温 6E29 / 热 70ED / 纯 7EAF」在码点上
/// 正好连成一段，一屏九行全是「xx 水」。排序是有的，只是这道排序在中文里
/// 等于没排。这里给出「人能读的顺序」用的键。
///
/// 取不到拼音（纯数字、符号、生僻到 lpinyin 也认不出的）就退回原文小写，
/// 至少是个稳定的顺序，不会因为「键为空」全挤到一堆。
String pinyinSortKey(String input) {
  final raw = input.trim();
  if (raw.isEmpty) return '';
  try {
    final out = PinyinHelper.getPinyinE(
      raw,
      separator: '',
      defPinyin: '',
      format: PinyinFormat.WITHOUT_TONE,
    ).toLowerCase();
    return out.isEmpty ? raw.toLowerCase() : out;
  } catch (_) {
    return raw.toLowerCase();
  }
}
