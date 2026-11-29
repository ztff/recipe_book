import 'package:material_ui/material_ui.dart';

/// 跨页跳转意图：选菜页点「搜菜谱」时，请 HomeShell 切到菜谱页、
/// 菜谱页把搜索框聚焦起来。
///
/// 用自增计数而不是 bool：连着点两次也能各触发一次，不用谁去复位。
final ValueNotifier<int> recipeSearchRequests = ValueNotifier<int>(0);

void requestRecipeSearch() => recipeSearchRequests.value++;
