# 135% 巡检：一页页截图，最后拼成一张总览图。
#
# 背景与判据见 docs/135-check.md；这里只管"把九个页面拍下来"。
# 用法（在仓库根目录或任意目录都行）：
#   pwsh -NoProfile -File .\tool\sweep-135.ps1
#   pwsh -NoProfile -File .\tool\sweep-135.ps1 -OutDir D:\toolchains\sweep135\1.9.67

param(
  [string]$OutDir = '',
  [string]$Adb = 'D:\toolchains\android-sdk\platform-tools\adb.exe',
  [string]$Package = 'com.yg.recipe_book.test'
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

if (-not (Test-Path -LiteralPath $Adb)) { throw "找不到 adb：$Adb" }
if ($OutDir -eq '') {
  $OutDir = Join-Path 'D:\toolchains\sweep135' (Get-Date -Format 'MMdd-HHmm')
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Invoke-Adb {
  param([string[]]$Command)
  $out = & $Adb @Command 2>&1
  if ($LASTEXITCODE -ne 0) { throw ("adb " + ($Command -join ' ') + ' 失败：' + ($out -join ' ')) }
  return $out
}

function Get-UiXml {
  Invoke-Adb @('shell', 'uiautomator', 'dump', '/sdcard/sweep.xml') | Out-Null
  (Invoke-Adb @('shell', 'cat', '/sdcard/sweep.xml')) -join "`n"
}

# 返回 content-desc 以 $Prefix 开头的所有节点的中心点，按 y 从大到小（屏幕下方优先）
function Find-DescPoints {
  param([string]$Xml, [string]$Prefix)
  $points = @()
  foreach ($m in [regex]::Matches($Xml, '<node[^>]*/?>')) {
    $node = $m.Value
    $desc = [regex]::Match($node, 'content-desc="([^"]*)"').Groups[1].Value
    if ($desc -eq '' ) { continue }
    $first = ($desc -split '&#10;')[0]
    if (-not $first.StartsWith($Prefix)) { continue }
    $b = [regex]::Match($node, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $b.Success) { continue }
    $x = ([int]$b.Groups[1].Value + [int]$b.Groups[3].Value) / 2
    $y = ([int]$b.Groups[2].Value + [int]$b.Groups[4].Value) / 2
    $points += [pscustomobject]@{ X = [int]$x; Y = [int]$y }
  }
  return $points | Sort-Object -Property Y -Descending
}

function Get-DescList {
  param([string]$Xml)
  $list = @()
  foreach ($m in [regex]::Matches($Xml, '<node[^>]*/?>')) {
    $desc = [regex]::Match($m.Value, 'content-desc="([^"]*)"').Groups[1].Value
    if ($desc -ne '') { $list += (($desc -split '&#10;')[0]) }
  }
  return $list
}

function Wait-Desc {
  param([string]$Prefix, [int]$TimeoutSeconds = 8)
  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  while ((Get-Date) -lt $deadline) {
    $xml = Get-UiXml
    $points = Find-DescPoints -Xml $xml -Prefix $Prefix
    if ($points.Count -gt 0) { return @{ Xml = $xml; Points = $points } }
    Start-Sleep -Milliseconds 400
  }
  throw ("等了 $TimeoutSeconds 秒也没见到「$Prefix」，当前屏幕上的元素：`n" +
    ((Get-DescList (Get-UiXml)) -join ' / '))
}

function Tap-Desc {
  param([string]$Prefix)
  $hit = Wait-Desc -Prefix $Prefix
  $p = $hit.Points[0]
  Invoke-Adb @('shell', 'input', 'tap', "$($p.X)", "$($p.Y)") | Out-Null
  Start-Sleep -Milliseconds 900
}

# 「关于」这一行的 content-desc 是「其他\n关于\n版本…」，不以「关于」开头（分组名在前），
# 所以按"包含"找，点它所在那行的中心。
function Tap-DescLike {
  param([string]$Needle)
  $xml = Get-UiXml
  foreach ($m in [regex]::Matches($xml, '<node[^>]*/?>')) {
    $node = $m.Value
    $desc = [regex]::Match($node, 'content-desc="([^"]*)"').Groups[1].Value
    if ($desc -eq '' -or -not $desc.Contains($Needle)) { continue }
    $b = [regex]::Match($node, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $b.Success) { continue }
    $x = ([int]$b.Groups[1].Value + [int]$b.Groups[3].Value) / 2
    $y = ([int]$b.Groups[2].Value + [int]$b.Groups[4].Value) / 2
    Invoke-Adb @('shell', 'input', 'tap', "$([int]$x)", "$([int]$y)") | Out-Null
    Start-Sleep -Milliseconds 900
    return
  }
  throw ("没找到含「$Needle」的元素，当前屏幕：`n" + ((Get-DescList $xml) -join ' / '))
}

function Shot {
  param([string]$Name)
  $path = Join-Path $OutDir ($Name + '.png')
  & $Adb exec-out screencap -p > $path
  if (-not (Test-Path -LiteralPath $path) -or (Get-Item -LiteralPath $path).Length -lt 1000) {
    throw "截图失败：$path"
  }
  return $path
}

function Back-To {
  param([string]$Expect)
  # 页面内返回箭头（不用 keyevent 4：连按两次会把 App 退到桌面）
  Tap-Desc '返回'
  Wait-Desc -Prefix $Expect | Out-Null
}

# ---------- 开拍 ----------

Write-Host "输出目录：$OutDir"
Invoke-Adb @('shell', 'am', 'force-stop', $Package) | Out-Null
Invoke-Adb @('shell', 'monkey', '-p', $Package, '-c', 'android.intent.category.LAUNCHER', '1') | Out-Null
Start-Sleep -Seconds 4

$shots = [System.Collections.Generic.List[object]]::new()
function Add-Shot {
  param([string]$Name, [string]$Cap)
  $p = Shot $Name
  $shots.Add([pscustomobject]@{ Path = $p; Cap = $Cap })
  Write-Host ("  拍好 " + $Name)
}

Wait-Desc -Prefix '菜谱' | Out-Null
Add-Shot '00-首页' '首页'

Tap-Desc '设置'
Wait-Desc -Prefix '外观与列表' | Out-Null
Add-Shot '01-设置' '设置'

Tap-Desc '外观与列表'
Wait-Desc -Prefix '跟随系统' | Out-Null
Add-Shot '02-外观与列表' '外观与列表'
Back-To '外观与列表'

Tap-Desc '烹饪模式'
Wait-Desc -Prefix '保持屏幕常亮' | Out-Null
Add-Shot '03-烹饪模式' '烹饪模式'
Back-To '烹饪模式'

Tap-Desc '底部导航栏'
Wait-Desc -Prefix '恢复默认顺序' | Out-Null
Add-Shot '04-底部导航栏' '底部导航栏'
Back-To '底部导航栏'

Tap-Desc '数据与备份'
Wait-Desc -Prefix '备份到 Download' | Out-Null
Add-Shot '05-数据与备份' '数据与备份'

Tap-Desc '封面体检'
Wait-Desc -Prefix '封面体检' | Out-Null
Add-Shot '06-封面体检' '封面体检'
Back-To '封面体检'

Back-To '识别'
Tap-Desc '识别'
Wait-Desc -Prefix '识别规则' | Out-Null
Add-Shot '07-识别' '识别'

Tap-Desc '识别规则'
Wait-Desc -Prefix '全部' | Out-Null
Add-Shot '08-识别规则' '识别规则'
Back-To '识别规则'

Back-To '外观与列表'
# 「关于」在最后一组，135% 下这一行会掉到屏外。节点一直存在（被合并进「其他」那个
# 大节点的 desc 里），所以不能按"找不找得到文字"来判断，要看它的 bounds 是否在屏内。
$swiped = 0
while ($swiped -lt 3) {
  $xml = Get-UiXml
  $visible = $false
  foreach ($m in [regex]::Matches($xml, '<node[^>]*/?>')) {
    if (-not $m.Value.Contains('关于')) { continue }
    $b = [regex]::Match($m.Value, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $b.Success) { continue }
    $y1 = [int]$b.Groups[2].Value
    $y2 = [int]$b.Groups[4].Value
    if ($y1 -ge 250 -and $y2 -le 2100) { $visible = $true; break }
  }
  if ($visible) { break }
  Invoke-Adb @('shell', 'input', 'swipe', '540', '1800', '540', '900', '300') | Out-Null
  Start-Sleep -Milliseconds 700
  $swiped++
}
Tap-DescLike '关于'
Wait-Desc -Prefix '获取更新' | Out-Null
Add-Shot '09-关于' '关于'

# ---------- 主流程（1.9.68 起）----------
# 设置页那九页只管"设置"，每天真正在用的是这五页。锚点都取页面上必然出现的一句话，
# 不认坐标：底栏三格按文字点，详情页按菜名点，清单入口按「清单 x / y」那条点的前缀点。

# 从关于回设置后，屏停在这一页的顶部，「关于」那行已经滚到折线以下、不在 desc 里，
# 所以这里等的是设置页第一行，不是「关于」。
Back-To '外观与列表'
Tap-Desc '菜谱'
Wait-Desc -Prefix '我的食谱' | Out-Null

# 详情页用「番茄牛腩汤」进去：这一屏有封面与无封面两种卡都露着，进哪张都一样。
Tap-DescLike '番茄牛腩汤'
Wait-Desc -Prefix '返回' | Out-Null
Add-Shot '10-详情' '详情（番茄牛腩汤）'

Tap-Desc '编辑'
Wait-Desc -Prefix '编辑菜谱' | Out-Null
Add-Shot '11-编辑菜谱' '编辑菜谱'
Back-To '番茄牛腩汤'

Back-To '我的食谱'
Tap-Desc '选菜'
Wait-Desc -Prefix '今天吃什么' | Out-Null
Add-Shot '12-选菜' '选菜'

# 1.9.73 起把「今天吃什么」弹层也拍进来：这一层是底部弹层，字号和间距跟
# 页面不是同一套写法（说明句曾是 12 号），最容易漏。
Tap-Desc '今天吃什么'
Wait-Desc -Prefix '就这些' | Out-Null
Add-Shot '12b-今天吃什么' '今天吃什么（弹层）'
# 只按一次返回：弹层盖在最上面，这一下撤掉的是弹层自己（连按两次才会退到桌面）。
Invoke-Adb @('shell', 'input', 'keyevent', '4') | Out-Null
Start-Sleep -Milliseconds 900
Wait-Desc -Prefix '今天吃什么' | Out-Null

Tap-Desc '清单'
Wait-Desc -Prefix '采购清单' | Out-Null
Add-Shot '13-采购清单' '采购清单'
Back-To '今天吃什么'

Tap-Desc '统计'
Wait-Desc -Prefix '统计' | Out-Null
Add-Shot '14-统计' '统计'

# ---------- 拼总览 ----------

$cols = 3
$pw = 300
$pad = 24
$capH = 26
$rows = [math]::Ceiling($shots.Count / $cols)
$colW = $pw
$cellW = $colW + $pad
$cellH = [int]($pw * 2400 / 1080) + $capH + $pad
$top = 96
$w = $pad + $cellW * $cols
$h = $top + $cellH * $rows + $pad

$bmp = New-Object System.Drawing.Bitmap($w, $h)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.InterpolationMode = 'HighQualityBicubic'
$g.TextRenderingHint = 'ClearTypeGridFit'
$g.Clear([System.Drawing.Color]::FromArgb(250, 247, 242))

$titleFont = New-Object System.Drawing.Font('Microsoft YaHei', 18, [System.Drawing.FontStyle]::Bold)
$capFont = New-Object System.Drawing.Font('Microsoft YaHei', 11)
$ink = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(42, 36, 30))
$sub = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(110, 100, 92))
$border = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(226, 218, 208), 1)

$g.DrawString('135% 巡检 · ' + (Split-Path -Leaf $OutDir), $titleFont, $ink, $pad, 18)
$g.DrawString('判据：无「…」截断；页面顶部、卡片下面、页脚三处说明同色同规格（docs/135-check.md）',
  $capFont, $sub, $pad + 2, 56)

for ($i = 0; $i -lt $shots.Count; $i++) {
  $cx = $pad + ($i % $cols) * $cellW
  $cy = $top + [math]::Floor($i / $cols) * $cellH
  $g.DrawString($shots[$i].Cap, $capFont, $ink, [float]$cx, [float]($cy))
  $dst = New-Object System.Drawing.Rectangle($cx, ($cy + $capH - 6), $pw, [int]($pw * 2400 / 1080))
  $img = [System.Drawing.Image]::FromFile($shots[$i].Path)
  $g.DrawImage($img, $dst)
  $g.DrawRectangle($border, $dst)
  $img.Dispose()
}

$sheet = Join-Path $OutDir '总览.png'
$bmp.Save($sheet, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$bmp.Dispose()

Write-Host ''
Write-Host ("总览图：" + $sheet)
Write-Host ('共 ' + $shots.Count + ' 页。逐页看两条：有没有「…」、三处说明是不是同一个灰。')


