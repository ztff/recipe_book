import '../platform/material_bridge.dart';

/// 跨页跳转意图：选菜页点「搜菜谱」时，请 HomeShell 切到菜谱页、
/// 菜谱页把搜索框聚焦起来。
///
/// 用自增计数而不是 bool：连着点两次也能各触发一次，不用谁去复位。
final ValueNotifier<int> recipeSearchRequests = ValueNotifier<int>(0);

void requestRecipeSearch() => recipeSearchRequests.value++;

/// 1.9.4：统计页空态卡的「去做第一道菜」——请 HomeShell 切到选菜页。
///
/// 空态卡不自己 push 一个页面：用户要去的是"挑一道菜"这个已有的 tab，
/// 新开一层再退出，会把底栏的层级关系弄乱。
final ValueNotifier<int> pickTabRequests = ValueNotifier<int>(0);

void requestPickTab() => pickTabRequests.value++;

/// 1.9.4：统计页一道菜都没有时的「记第一道菜」——请 HomeShell 切到菜谱页，
/// 菜谱页自己的空态里有记菜入口。
final ValueNotifier<int> recipesTabRequests = ValueNotifier<int>(0);

void requestRecipesTab() => recipesTabRequests.value++;
