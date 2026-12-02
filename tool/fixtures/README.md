# 巡检夹具

`sweep-135.ps1` 要拍裁切页和复核页，这两页都得先过系统选图（photopicker），所以先
把这里的图 `adb push` 进模拟器相册，再在选图器里按格子位置取。

| 文件 | 尺寸 | 用途 |
| --- | --- | --- |
| `cover16x9.png` | 1600×900 | 第 15 页「裁切页」取**第 2 格**：16:9 比视口矮，验的是"图居中、不贴顶" |
| `recipe-shot.png` | 1080×2400 | 第 16 页「检查配图」取**第 1 格**：竖版长图，试图让解析器认出「用料 / 第 N 步」 |

推送顺序就是格子顺序：photopicker 按拍摄时间倒排，**最后推的排第一**。所以脚本先推
`cover16x9.png`、后推 `recipe-shot.png`，结果 `recipe-shot` 在第 1 格、`cover16x9` 在第 2 格。

```powershell
$adb = 'D:\toolchains\android-sdk\platform-tools\adb.exe'
& $adb push tool\fixtures\cover16x9.png  /sdcard/Pictures/cover16x9.png
& $adb push tool\fixtures\recipe-shot.png /sdcard/Pictures/recipe-shot.png
& $adb shell content call --uri content://media/external/images/media --method scan_volume
```

图库里没有这两张时给脚本加 `-SkipCropPages`，它会跳过第 15、16 页、照出前 16 页。

## 待办

`recipe-shot.png` 现在只能让解析器认出"成品图"这一块，`第1步 / 第2步` 那几行没被切成
步骤，所以第 16 页落的是「这张图没截到配图，可以直接完成」的空态（排版本身是验过的，
那句话正是 1.9.81 改到 13 号的那行）。要让这一页出「封面 + 第 1、2、3 步」的列表，
夹具得更像一张真截图：行距、字号、缩进都按真机 135% 下的详情页来画，别用纯文本排版。

判据：`lib/core/screenshot_parser_rules.dart` 里 `_ingredientHeaders` 认「用料 / 食材 /
配料 …」，`_stepHeader` 认 `^(步骤|第)\s*(\d+)\s*(步)?`。
