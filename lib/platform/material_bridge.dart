/// Material 底座的**唯一**出口（A1 桥接收口，1.7.47 起）。
///
/// 规矩只有一条：`lib/` 下除了本文件，**不允许**出现
/// `package:material_ui/...`。所有页面、组件外壳、core 一律 import 这里。
///
/// 为什么这么收：
/// 1. 以后谁想再往页面里塞 Material 组件，必须先改本文件的白名单，改不动就编不过；
/// 2. 真要有一天把 Material 底座换掉，只改这一个文件的 export，不用动 41 个文件；
/// 3. `scripts/check_material_free.ps1` 只检查一个规则，跑起来不到 1 秒。
///
/// 本文件只做转导出，**不写任何逻辑** —— 一旦有逻辑它就会长成第二个主题层。
///
/// 白名单原则：只登记「M3E 没有、但底座必须用」的东西。
/// 骨架（Scaffold）、应用外壳（MaterialApp）、主题（Theme/ThemeData/ColorScheme）、
/// 路由（MaterialPageRoute）、图标常量（Icons）、文本输入与选择、
/// 以及 M3E 组件内部回调里会露出来的 Material 类型（这些不导出，
/// 页面就无法给 M3E 组件传参）。
library;

// 基础 widgets 层：这个是 Flutter 自带的，不属于 Material，可以整体放行。
export 'package:flutter/widgets.dart';

export 'package:material_ui/material_ui.dart'
    show
        // ── 应用外壳与主题 ─────────────────────────────
        MaterialApp,
        Material,
        Theme,
        ThemeData,
        ThemeMode,
        ColorScheme,
        DynamicSchemeVariant,
        Typography,
        TextTheme,
        // ── 页面底板与导航 ─────────────────────────────
        Scaffold,
        ScaffoldMessenger,
        MaterialPageRoute,
        MaterialLocalizations,
        NavigationBar,
        NavigationRail,
        // ── 顶栏与栏位 ────────────────────────────────
        AppBar,
        SliverAppBar,
        AppBarTheme,
        // ── 按钮 ────────────────────────────────────
        FilledButton,
        TextButton,
        OutlinedButton,
        IconButton,
        FloatingActionButton,
        ButtonStyle,
        // ── 容器与列表 ────────────────────────────────
        Card,
        CardThemeData,
        ListTile,
        SwitchListTile,
        InkWell,
        // ── 选择类 ──────────────────────────────────
        ChoiceChip,
        FilterChip,
        InputChip,
        ActionChip,
        SegmentedButton,
        DropdownButton,
        DropdownButtonFormField,
        PopupMenuButton,
        Slider,
        // ── 文本输入与选择 ────────────────────────────
        TextField,
        TextFormField,
        InputDecoration,
        SelectableText,
        // ── 弹窗 ────────────────────────────────────
        Dialog,
        AlertDialog,
        // 1.9.126（U20r）：开源许可页。M3E 没有对应组件，而这一页是
        // framework 自带的列表（第三方包的 LICENSE 由 pub 自动注册），
        // 自己重画一遍只会丢内容。只在关于页的一个文字按钮后面调它。
        showLicensePage,
        // ── 反馈与进度 ────────────────────────────────
        LinearProgressIndicator,
        // ── 图标与颜色 ────────────────────────────────
        Icons,
        Colors,
        // ── 本地化（1.9.114）────────────────────────────
        // 界面文案是硬编码中文，但 framework 自带的那几句语义串要靠
        // MaterialLocalizations 换成中文（否则读屏在弹窗遮罩上念「Dismiss」）。
        GlobalMaterialLocalizations;
