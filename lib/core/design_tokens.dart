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

  /// 底部导航栏内容高度（不含浮起留白，也不含系统手势条）。
  ///
  /// 1.9.120 从 80 压到 72：80 那一档是 M3 NavigationBar 的默认高，
  /// 用在"贴底一条带"上合适；浮成胶囊之后，80 撑出来是一枚横躺的椭圆，
  /// 不是胶囊。
  ///
  /// 1.9.122 从 72 压到 64：72 仍是"M3 baseline 档"的估算。实测 135% 字号下
  /// 真实高度是 110——其中 24 是**重复算了两遍的手势条**（外层胶囊让过一次，
  /// 里面 NavigationBar 的 safeArea 又让一次，全堆在文字下方），另有 16 是
  /// baseline 档上下各 8 的额外内边距。改用 M3E 的 flexible 档
  /// （`M3ENavBarSize.small`）+ 关掉内层 safeArea 之后，100% 字号实测正好 64dp，
  /// 135% 是 70dp。这个数只作"还没测到"时的兜底，现役口径是实测。
  static const double navBarHeight = 64;

  /// 底栏与屏幕左 / 右两边留的空白（1.9.120 从 8 收到 28）。
  ///
  /// 1.9.85 四周同留 8，读出来仍是一条"几乎通栏的横带"——屏宽 411 时
  /// 两边各 8，胶囊宽 395，和通栏只差一指。收窄到 28 之后宽度 355，
  /// 两侧各有三指宽的白，才真的"浮"起来。
  static const double barInsetX = 28;

  /// 底栏与屏幕下沿的空白（系统手势条的高度另外加）。
  static const double barInsetBottom = 12;

  /// 底栏占掉的高度：内容 + 底部留白。提示条 / 页面留白都按它算。
  static const double navBarInset = navBarHeight + barInsetBottom;

  /// 系统手势条的高度（逻辑像素）。
  ///
  /// **不能用 `MediaQuery.viewPaddingOf`**：主壳的 Scaffold 在
  /// `extendBody: true` 时会把 body 的底部 viewPadding 清成 0（它认为 body
  /// 已经铺满，安全区归自己管），于是页面里读到的永远是 0——虚拟键机上
  /// 一切正常，手势导航机上底部就差一截。这里直接问 View，拿到的是屏幕
  /// 原始值，不受 Scaffold 那层 remove 影响。
  static double gestureBarOf(BuildContext context) {
    final view = View.of(context);
    return view.viewPadding.bottom / view.devicePixelRatio;
  }

  /// 可滚动内容底部要留的高度（1.9.121 · U19e）。
  ///
  /// 1.9.120 的底栏是"body 被压缩 84"的布局，页面底部留 [listBottom]=100
  /// 就够。1.9.121 主壳开了 `extendBody: true`（磨砂背后要真有内容在动），
  /// body 变成全屏高，底栏**盖在内容上**——这时留白必须按底栏**实测**高度
  /// 让位，不能再估：底栏是 M3E 的 NavigationBar，高度按内容算，135% 字号下
  /// 比 100% 字体时高 6dp，估的值必然不够。
  ///
  /// 现役入口是 `listBottomClearanceOf(context)`（core/bottom_bar_extent.dart），
  /// 它读主壳量出来的真实高度。本常量只作"没测量时"的兜底估计。
  static const double listBottom = navBarInset + lg;
}

/// 阴影：全站只留这一条（1.9 P0）。
///
/// 只有"浮起来"的东西才配用它：今日卡、FAB 下沿、1.9.120 起加上的浮起底栏。
/// 普通卡片靠 1px 描边立边界，不叠阴影——大范围模糊的投影会让整屏发脏，
/// 这是廉价感最常见的来源。
///
/// 类型是 [BoxShadow] 而不是基类 [Shadow]：唯一的落点是 `BoxDecoration.boxShadow`，
/// 而它不收 `Shadow`（1.9.120 加底栏阴影时才发现这一点，之前这个常量没有任何调用点）。
abstract final class AppShadows {
  /// 光从上来：垂直偏移 2、模糊 8、墨色 5%。
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0D241A13), offset: Offset(0, 2), blurRadius: 8),
  ];
}

/// 圆角：三族——控件（[control] / [field]）、容器（[card]）、胶囊（[pill] / [bar]）。
///
/// 1.9.124 批三清账：原来写的是"3 档 + 胶囊"，但账面混进过两个不算档的东西。
/// [sheet] 28 定义了一整年、一个引用都没有（底部弹层实际走 [card]），已删；
/// [bar] 36 不是档而是几何值——内容高 72 取一半才成胶囊，和 [pill] 同族。
/// 所以真正要收的档位并没有第四档可收，别再动 [field]。
abstract final class AppRadius {
  /// 输入框、按钮、chip 这类控件。
  static const double control = 12;

  /// 输入框专用：比控件再圆一点，摸起来像一块软底的输入槽。
  ///
  /// 和 [control] 是同一个家族的两级，不是多一个档。
  static const double field = 16;

  /// 卡片、列表项容器。
  static const double card = 20;

  /// 胶囊形（人数、标签）。
  static const double pill = 999;

  /// 浮起来的底栏。
  ///
  /// 1.9.85 定的 24：在 8 的留白里 20 看着还是"一条带"，24 才读得出是一枚胶囊。
  /// 1.9.120 留白收到 28、内容压到 72，圆角跟着提到 **36**——正好是高度的一半，
  /// 上下两端各是一个半圆，这才叫胶囊；24 在 72 高的块上只算"圆角矩形"。
  static const double bar = 36;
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

/// 色卡上那个菜名首字（1.9.126）。
///
/// 它**不是文字**，是一块压在纯色面上的水印：不参与字阶、不跟用户字号缩放，
/// 尺寸只按它所在的那块版面反算。所以不放进 [AppType]——放进去会被"字阶必须递增"
/// 那条测试当成一档字号。也因为同样的理由，`type_scale_guard_test` 允许这几个
/// 数是字面量之外的常量。
///
/// 1.9.126 收口：三个常量是"量出来的落点"，真正要守的是 [heightRatio]。
/// 早先网格写死 64——179×101 的格子里占去六成高，而首页大卡 96 只占四成，
/// 同一个首字从首页点进选菜页会"长大一号"。现在凡是能拿到自身高度的都走
/// [forHeight]，三个常量留给"尺寸本来就写死"的那几处（46 方块之类）。
abstract final class AppCoverMark {
  /// 水印字号占色块高度的比例。
  ///
  /// 0.42 是从已经验收的两处倒推的：首页大卡 231 高 → 97（原 96），
  /// 详情头图 220 高 → 92（原 96）。网格 101 高 → 42，比原来的 64 小得多——
  /// 那正是这轮要修的不一致。
  static const double heightRatio = 0.42;

  /// 按色块高度反算水印字号，收敛在 [thumb] 与 [card] 之间。
  ///
  /// 拿不到高度（0 / 负数 / 无穷）时给 [grid]：宁可偏小，也不要一块顶满的印章。
  static double forHeight(double height) {
    if (!height.isFinite || height <= 0) return grid;
    return (height * heightRatio).clamp(thumb, card);
  }

  /// 16:9 大色卡（首页第一张无图的菜、今日卡）上，96 号左右刚好填满封面。
  static const double card = 96;

  /// 选菜页两列网格，格子只有半屏宽。
  static const double grid = 64;

  /// 「今天吃什么」结果行左侧那枚 46×46 的缩略图。
  static const double thumb = 22;

  /// 大色卡 / 网格上首字的透明度（1.9.126 分亮度）。
  ///
  /// 原来是同一档 0.07。深色下首字是亮字压深底，同一个透明度对比更高——
  /// 实拍里深色网格的「番 / 可」比浅色响一截，水印变成了半个标题。
  /// 深色降一档到 0.05，浅色保持 0.07：两边读起来的重量才对得上。
  static double alphaOf(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark ? 0.05 : 0.07;

  /// 46 方块缩略图上的首字透明度。
  ///
  /// 面积只有大卡的四分之一左右，字号 22，同样的透明度在这么小的块上几乎看不见，
  /// 所以基础档比大卡高一档（浅色 0.10 / 深色 0.07），同理由亮度分档。
  static double thumbAlphaOf(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark ? 0.07 : 0.10;
}

/// 主题开关：1.7.39 期间保留一键退回旧观感的能力。
///
/// 换主题这种事最怕"改完发现某页崩了又退不回去"，留这个常量，
/// 出问题把它置 false 就回到 1.7.38 的观感，其余代码不用动。
const bool kUseExpressiveTheme = true;
