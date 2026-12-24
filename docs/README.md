# 项目文档索引

> 基线版本：`1.9.151+2220`（2026-12-24）；更新历史见 `CHANGELOG.md` 顶部「1.9.151」
> 项目入口：[README.md](../README.md)；更新历史：[CHANGELOG.md](../CHANGELOG.md)

本目录保存设计规范、测绘/方案、识别链路、过程与历史记录。文件名保持不变，避免代码注释和旧文档中的路径引用断链；新增文档请在本索引登记。

## 根目录文档

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [README.md](../README.md) | 现行 | 项目介绍、功能、构建、隐私、已知限制、发布与签名 |
| [CHANGELOG.md](../CHANGELOG.md) | 现行 | 按版本倒序的更新历史；GitHub Release 正文取对应版本条目 |
| [NEXT.md](../NEXT.md) | 现行 | 当前版本验收清单与历史版本清单 |
| [FEATURE_MAP.md](../FEATURE_MAP.md) | 现行 | 1.9.151 功能测绘、当前缺口、建议顺序与 1.7.28 旧缺口对照 |
| [CODE_REVIEW.md](../CODE_REVIEW.md) | 现行 | 三轮代码审查记录；当前基线 1.9.151，第三轮见文件顶部 |

## 设计规范与 UI

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [ui-framework.md](ui-framework.md) | 现行规范 | UI 框架 v1：排版、字阶、配色、动效总纲 |
| [ui-plan-1.10.md](ui-plan-1.10.md) | 待排期方案 | 1.10 观感升级方案 v3（按源码复核） |
| [ui-effects-plan.md](ui-effects-plan.md) | 规划参考 | 光影与特效：可做/不做清单 |
| [plan-step-animated-image.md](plan-step-animated-image.md) | 已落地（1.9.151） | 步骤配图支持 GIF / 动态 WebP：原样保留字节、禁止裁剪、备份不变 |
| [ui-inspiration-mymusic.md](ui-inspiration-mymusic.md) | 参考资料 | myMusic 界面机制拆解 |
| [135-check.md](135-check.md) | 现行工具说明 | 135% 字号巡检截图流程与 `tool/sweep-135.ps1` 说明 |

## UI 测绘与历史记录

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [ui-issues-ledger.md](ui-issues-ledger.md) | 历史总账（测绘于 1.9.119） | UI 问题清单、方案与证据归档 |
| [ui-review-1.9.md](ui-review-1.9.md) | 历史记录（1.9.4 起） | 1.9 系列界面体检与优化方案长文 |
| [ui-list-rhythm-1.9.md](ui-list-rhythm-1.9.md) | 历史方案 | 有图/无图列表混排节奏方案 |
| [a3-plan.md](a3-plan.md) | 已落地（1.9.127） | 页面左边缘与页级内边距测绘 |
| [a4-plan.md](a4-plan.md) | 已落地（1.9.127） | 控件内部内边距测绘 |
| [a5-plan.md](a5-plan.md) | 已落地（1.9.127） | 卡片外三层间距 |
| [a6-plan.md](a6-plan.md) | 已落地（1.9.127） | 编辑页表单字段节奏 |
| [a7-plan.md](a7-plan.md) | 已落地（1.9.127） | 卡内标题/副标题与标签/说明立名 |
| [a8-plan.md](a8-plan.md) | 已落地（1.9.127） | 用料行横向内边与字阶测绘 |

## OCR 与识别

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [ocr-parser-map.md](ocr-parser-map.md) | 现行参考 | 截图识别链路测绘：步骤、判据与阈值 |
| [ocr-diagnostics.md](ocr-diagnostics.md) | 历史体检（1.9.105） | 20 份真机留档的识别质量体检 |
| [ocr-stress-1.9.96.md](ocr-stress-1.9.96.md) | 历史压测（1.9.96） | OCR 多样本压力测试记录 |

## 待办、过程与数据

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| [backlog.md](backlog.md) | 现行待办池 | 按“值不值得做”排序的未完成需求与判据 |
| [changes-19127.md](changes-19127.md) | 历史改动清单 | 1.9.127 改动逐文件记录（已并入 1.9.150 提交） |
| [data-fix-huiguorou.md](data-fix-huiguorou.md) | 历史记录 | “回锅肉”菜谱数据修复记录 |
| [process-log.md](process-log.md) | 历史记录 | 流程违规与复盘记录 |

## 推荐阅读顺序

1. **第一次接手**：`README.md` → `CHANGELOG.md` → `NEXT.md` → 本索引 → `ui-framework.md` → `backlog.md`
2. **改界面/排版**：`ui-framework.md` → `ui-issues-ledger.md` → `135-check.md`
3. **改识别/链接导入**：`ocr-parser-map.md` → `test/link_recipe_parser_test.dart`、`test/link_fetch_security_test.dart`、`test/xiaohongshu_ocr_test.dart`
4. **准备发版**：`README.md` 的「发布与签名」→ `CHANGELOG.md` → GitHub Actions

## 维护约定

- 功能或行为变化时，同步更新根目录 `CHANGELOG.md`、`NEXT.md`，必要时更新 `README.md` 的特性、隐私与已知限制。
- 方案落地后在本索引和对应文档标明版本/状态，避免长期保留“待批”“未提交”等过时表述。
- 历史记录保留原始证据和结论，新结论追加到文末，不改写当时的实测数据。
- 测试夹具和文档不包含密钥、签名材料、真实用户隐私信息；真实作者名/主页/签名链接统一使用占位值。