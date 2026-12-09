/// 1.7.39 起的设计基线：界面里所有间距、圆角、字号只允许从这里取值。
///
/// 之前全项目用到了 11 种圆角和 12 种间距组合（`fromLTRB(16,8,16,32)`
/// 写过 7 遍），改一个地方要翻十几个文件。收成有限的几档之后，
/// 新页面只能"挑一档"，没法再随手写 magic number。
library;

import '../platform/material_bridge.dart';

/// 间距：只留 6 档，全部是 4 的倍数。
abstract final class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// 页面左右留白统一用它，别再用 12 或 20。
  ///
  /// 1.8.7 从 16 收到 20：16 的时候左右两条边距和内容之间的缝隙一样宽，
  /// 整页看不出「边界」，加宽到 20 之后正文才明显被"放进纸上"。
  static const double page = 20;

  /// 模块与模块之间（1.9 P0 定名）。等于 [xxl]。
  ///
  /// 规矩：**模块间距 = 组内间距 × 2**。卡片之间 12，两块内容之间就必须 32，
  /// 否则整页是"平的"——1.8.7 之前卡片内距 14、卡间距 12，两个数几乎相等，
  /// 眼睛分不出哪是一张卡、哪是一段。
  static const double section = 32;

  /// 卡片与卡片之间。
  static const double cardGap = 12;

  /// 列表最后一项离底栏的距离（原来各处 24/32 混用）。
  static const double pageBottom = 32;

  /// 可滚动列表底部给底栏让出的高度。
  ///
  /// 1.9.85 从 96 提到 104：底栏浮起来之后下面多出 8 的留白，列表最后一行
  /// 会从胶囊底下透出来——这一档必须跟着底栏一起动，不然就压着最后一条。
  static const double listBottom = 104;

  /// 底部导航栏内容高度（不含浮起留白，也不含系统手势条）。
  static const double navBarHeight = 80;

  /// 底栏浮起后与屏幕左 / 右 / 下三边留的空白。
  ///
  /// 四周同宽才像"浮起来的一片"，只留底下会变成贴在左右边缘的横条。
  static const double barFloat = 8;

  /// 底栏占掉的高度：内容 + 浮起留白。提示条 / 页面留白都按它算。
  static const double navBarInset = navBarHeight + barFloat;
}

/// 阴影：全站只留这一条（1.9 P0）。
///
/// 只有"浮起来"的东西才配用它：今日卡、FAB 下沿。普通卡片靠 1px 描边立边界，
/// 不叠阴影——大范围模糊的投影会让整屏发脏，这是廉价感最常见的来源。
abstract final class AppShadows {
  /// 光从上来：垂直偏移 2、模糊 8、墨色 5%。
  static const List<Shadow> card = [
    Shadow(
      color: Color(0x0D241A13),
      offset: Offset(0, 2),
      blurRadius: 8,
    ),
  ];
}

/// 圆角：3 档 + 胶囊。Material 3 Expressive 整体比原来的 16 更圆。
abstract final class AppRadius {
  /// 输入框、按钮、chip 这类控件。
  static const double control = 12;

  /// 输入框专用：比控件再圆一点，摸起来像一块软底的输入槽。
  static const double field = 16;

  /// 卡片、列表项容器。
  static const double card = 20;

  /// 底部弹层（随机挑菜、改清单项）。
  static const double sheet = 28;

  /// 胶囊形（人数、标签）。
  static const double pill = 999;

  /// 浮起来的底栏。比卡片（20）再圆一档：它四周都是屏幕边缘，
  /// 20 在 8 的留白里看着还是"一条带"，24 才读得出是一枚胶囊。
  static const double bar = 24;
}

/// 封面照片的比例：**全站唯一出处**（1.9.1）。
///
/// 列表图文卡、今日卡都用它。以前列表卡是 4:3、今日卡 16:9，一张列表里的
/// 图（264dp）比首页头牌（198dp）还高，层级是倒的；统一到 16:9 之后
/// 三处照片同高，整页是一条等宽的照片带。
///
/// 16:9 是既有的比例（`docs/ui-framework.md` §5 只允许 4:3 / 16:9 / 1:1），
/// 不是新开一档。
const double kCoverAspect = 16 / 9;

/// 字阶：固定五级，**禁止第六级**（1.9 P0）。
///
///   Display 30 / 1.1  / 600 / -0.8   页面大标题，一屏最多一处
///   Title   20 / 1.3  / 600 / -0.2   区块标题、菜名
///   Body    15 / 1.55 / 400          正文、步骤
///   Caption 13 / 1.4  / 400          元信息
///   Label   11.5 / 1.25 / 500        标签、单位、栏目标签
///
/// 需要弱化的时候改颜色（onSurfaceVariant），不要新开一档字号——中文页面上
/// 字号只要超过五档，怎么看都像素材拼的。
abstract final class AppType {
  static const double display = 30;
  static const double title = 20;
  static const double body = 15;
  static const double caption = 13;
  static const double label = 11.5;

  /// 紧凑卡片的菜名（列表行右侧那一版）。
  ///
  /// 比 [body] 大一档、比 [title] 小四档：同一行里下面紧跟一行 13 号的
  /// 「20 分钟 · 简单」，菜名再往上顶到 20 号就把那行压没了。
  static const double cardTitle = 16;

  /// 做菜页的计时读数（1.9.103）。
  ///
  /// 做菜时手机放在台面上、人在半米外，读数要比正文再大一档才扫得清；
  /// 但它不是一个标题，所以不借 [title]。数字用 tabular figures 对齐，
  /// 秒数跳动时不会左右抖。
  static const double timer = 17;

  /// 中文在各家系统字体上的字重映射不一致，标题至少隔两级用。
  static const FontWeight titleWeight = FontWeight.w600;
  static const FontWeight bodyWeight = FontWeight.w400;

  static const double titleHeight = 1.3;
  static const double bodyHeight = 1.55;

  /// 步骤正文的行高（1.9.87）。
  ///
  /// 比 [bodyHeight] 松一档：步骤是一串连续动作句，读的时候眼睛要"顺着往下
  /// 走"，1.55 在 15sp 上是 23.25 的行盒，两行之间离得太近。只给步骤用，
  /// 别拿它替换 bodyHeight——用料表、说明段这些短句段落松了会散。
  static const double stepHeight = 1.62;
}

/// 主题开关：1.7.39 期间保留一键退回旧观感的能力。
///
/// 换主题这种事最怕"改完发现某页崩了又退不回去"，留这个常量，
/// 出问题把它置 false 就回到 1.7.38 的观感，其余代码不用动。
const bool kUseExpressiveTheme = true;
