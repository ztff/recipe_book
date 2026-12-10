# OCR 多样本压力测试：把一批图逐张喂给「从图片识别菜谱」，记录每张的识别结果。
#
# 用法：
#   pwsh -NoProfile -File .\ocr-stress.ps1                      # 跑全部样本
#   pwsh -NoProfile -File .\ocr-stress.ps1 -Only B1              # 只跑名字含 B1 的
#   pwsh -NoProfile -File .\ocr-stress.ps1 -Only A1 -KeepApp     # 跑完不重置 App
#
# 输出：<OutDir>\<样本名>.xml（检查配图页语义树）、.png（截图）、result.csv（汇总）
param(
  [string]$SamplesDir = 'D:\toolchains\ocr-stress\samples',
  [string]$OutDir = 'D:\toolchains\ocr-stress\run',
  [string]$Adb = 'D:\toolchains\android-sdk\platform-tools\adb.exe',
  [string]$Package = 'com.yg.recipe_book.test',
  [string[]]$Only = @(),
  [switch]$KeepApp
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Adb)) { throw "找不到 adb：$Adb" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Invoke-Adb {
  param([string[]]$Command)
  $out = & $Adb @Command 2>&1
  if ($LASTEXITCODE -ne 0) { throw ("adb " + ($Command -join ' ') + ' 失败：' + ($out -join ' ')) }
  return $out
}

function Get-UiXml {
  & $Adb shell uiautomator dump /sdcard/ocr.xml 2>&1 | Out-Null
  $xml = (& $Adb shell cat /sdcard/ocr.xml 2>&1) -join "`n"
  if ($xml -notmatch '<hierarchy') { throw "uiautomator 没拿到界面" }
  return $xml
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

function Find-DescPoints {
  param([string]$Xml, [string]$Prefix)
  $points = @()
  foreach ($m in [regex]::Matches($Xml, '<node[^>]*/?>')) {
    $desc = [regex]::Match($m.Value, 'content-desc="([^"]*)"').Groups[1].Value
    if ($desc -eq '') { continue }
    if (-not (($desc -split '&#10;')[0]).StartsWith($Prefix)) { continue }
    $b = [regex]::Match($m.Value, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $b.Success) { continue }
    $points += [pscustomobject]@{
      X = [int](([int]$b.Groups[1].Value + [int]$b.Groups[3].Value) / 2)
      Y = [int](([int]$b.Groups[2].Value + [int]$b.Groups[4].Value) / 2)
    }
  }
  return $points | Sort-Object -Property Y -Descending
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
  throw ("等了 $TimeoutSeconds 秒没见到「$Prefix」，当前：`n" + ((Get-DescList (Get-UiXml)) -join ' / '))
}

function Test-Desc {
  param([string]$Prefix, [int]$TimeoutSeconds = 4)
  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  while ((Get-Date) -lt $deadline) {
    try {
      if ((Find-DescPoints -Xml (Get-UiXml) -Prefix $Prefix).Count -gt 0) { return $true }
    } catch { }
    Start-Sleep -Milliseconds 400
  }
  return $false
}

function Tap-Desc {
  param([string]$Prefix, [int]$TimeoutSeconds = 8)
  $hit = Wait-Desc -Prefix $Prefix -TimeoutSeconds $TimeoutSeconds
  $p = $hit.Points[0]
  Invoke-Adb @('shell', 'input', 'tap', "$($p.X)", "$($p.Y)") | Out-Null
  Start-Sleep -Milliseconds 900
}

# App 选完图会打 `ocr pick:`（release 包里 debugPrint 照常进 logcat）。
# 这是判断「到底选没选上」最硬的信号 —— 没有它，识别流程根本没启动。
function Test-OcrPicked {
  $out = (& $Adb logcat -d -t 120 2>&1) -join "`n"
  return ($out -match 'ocr pick:')
}

# 图库里多一张图就多一格，已删条目还会留一个点不中的空格子。跑之前把非当前样本
# 的图片挪进 /sdcard/ocr_hold，跑完再放回去 —— 让网格里只有一张，点第一格必中。
function Move-Gallery {
  param([switch]$Restore)
  Invoke-Adb @('shell', 'mkdir', '-p', '/sdcard/ocr_hold') | Out-Null
  if ($Restore) {
    $held = (& $Adb shell ls /sdcard/ocr_hold 2>&1) -join "`n"
    foreach ($f in ($held -split "`n")) {
      $n = $f.Trim()
      if ($n -match '\.(png|jpg|jpeg)$') {
        Invoke-Adb @('shell', 'mv', "/sdcard/ocr_hold/$n", '/sdcard/Pictures/') | Out-Null
      }
    }
    return
  }
  # adb shell 在 Windows 上回的是 CRLF，按 `n 切完每行尾巴还挂着 \r。
  # 不 Trim 的话 `\.png$` 一条都匹配不上，图一张也挪不走 —— 选图器第一格
  # 还是 cover16x9.png 这种旧图，点下去识别的是别的样本的内容（B21 的真因）。
  # 后缀也放开到 jpg：只认 png 的话，压测之外的图会一直占着第一格。
  $list = (& $Adb shell ls /sdcard/Pictures 2>&1) -join "`n"
  foreach ($f in ($list -split "`n")) {
    $n = $f.Trim()
    if ($n -match '\.(png|jpg|jpeg)$' -and $n -notlike 'ocr-*') {
      Invoke-Adb @('shell', 'mv', "/sdcard/Pictures/$n", '/sdcard/ocr_hold/') | Out-Null
    }
  }
}

function Tap-DescLike {
  param([string]$Needle)
  $xml = Get-UiXml
  $cands = @()
  foreach ($m in [regex]::Matches($xml, '<node[^>]*/?>')) {
    $desc = [regex]::Match($m.Value, 'content-desc="([^"]*)"').Groups[1].Value
    if ($desc -eq '' -or -not $desc.Contains($Needle)) { continue }
    $b = [regex]::Match($m.Value, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $b.Success) { continue }
    $x1 = [int]$b.Groups[1].Value; $y1 = [int]$b.Groups[2].Value
    $x2 = [int]$b.Groups[3].Value; $y2 = [int]$b.Groups[4].Value
    $cands += [pscustomobject]@{
      X = [int](($x1 + $x2) / 2); Y = [int](($y1 + $y2) / 2)
      Area = ($x2 - $x1) * ($y2 - $y1)
    }
  }
  if ($cands.Count -gt 0) {
    $p = ($cands | Sort-Object Area)[0]
    Invoke-Adb @('shell', 'input', 'tap', "$($p.X)", "$($p.Y)") | Out-Null
    Start-Sleep -Milliseconds 900
    return
  }
  throw ("没找到含「$Needle」的元素，当前：`n" + ((Get-DescList $xml) -join ' / '))
}

function Tap-PhotoTile {
  param([string]$Xml, [int]$Index)
  $tiles = @()
  foreach ($m in [regex]::Matches($Xml, '<node[^>]*/?>')) {
    $desc = [regex]::Match($m.Value, 'content-desc="([^"]*)"').Groups[1].Value
    if (-not $desc.StartsWith('Photo taken')) { continue }
    $b = [regex]::Match($m.Value, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $b.Success) { continue }
    $tiles += [pscustomobject]@{
      X = [int](([int]$b.Groups[1].Value + [int]$b.Groups[3].Value) / 2)
      Y = [int](([int]$b.Groups[2].Value + [int]$b.Groups[4].Value) / 2)
    }
  }
  $tiles = $tiles | Sort-Object Y, X
  if ($tiles.Count -le $Index) { throw "图库里只有 $($tiles.Count) 张，取不到第 $($Index + 1) 张" }
  Invoke-Adb @('shell', 'input', 'tap', "$($tiles[$Index].X)", "$($tiles[$Index].Y)") | Out-Null
  Start-Sleep -Seconds 3
}

function Shot {
  param([string]$Path)
  Invoke-Adb @('shell', 'screencap', '-p', '/data/local/tmp/ocr-shot.png') | Out-Null
  & $Adb pull /data/local/tmp/ocr-shot.png $Path 2>&1 | Out-Null
}

function Reset-App {
  Invoke-Adb @('shell', 'input', 'keyevent', '4') | Out-Null
  Start-Sleep -Milliseconds 700
  Invoke-Adb @('shell', 'am', 'force-stop', $Package) | Out-Null
  Invoke-Adb @('shell', 'am', 'force-stop', 'com.google.android.photopicker') | Out-Null
  Invoke-Adb @('shell', 'monkey', '-p', $Package, '-c', 'android.intent.category.LAUNCHER', '1') | Out-Null
  Start-Sleep -Seconds 5
  Wait-Desc -Prefix '菜谱' | Out-Null
}

# 把样本推进图库。
#
# 文件名必须每张、每次运行都不同。同名重建时 MediaStore 会复用同一行（_id 不变、
# date_added 不更新），选图器里这一格还挂在旧缩略图上，点它不回任何结果，脚本等
# 「检查配图」等到超时，App 侧看起来就是「识别返回空」——2026-12-09 查了半天的
# A4/A5/A7/A8 全是这个假象，不是 OCR 的问题。
function Push-Sample {
  param([string]$File)
  $id = ((Split-Path -Leaf $File) -split '-')[0]
  $bn = "ocr-$id-$(Get-Date -Format 'HHmmss').png"
  # 先删索引里的行，再删文件：只 rm 文件的话 MediaStore 行会留成幽灵，选图器里
  # 多出一个点不中的空格子，第一格就不再是新图了。
  Invoke-Adb @('shell', 'content', 'delete', '--uri', 'content://media/external/images/media',
    '--where', "_display_name LIKE 'ocr-%'") | Out-Null
  Invoke-Adb @('shell', 'rm', '-f', '/sdcard/Pictures/ocr-*.png') | Out-Null
  Move-Gallery
  Invoke-Adb @('shell', 'am', 'force-stop', 'com.google.android.photopicker') | Out-Null
  Start-Sleep -Milliseconds 400
  Invoke-Adb @('push', $File, "/sdcard/Pictures/$bn") | Out-Null
  Invoke-Adb @('shell', 'am', 'broadcast', '-a', 'android.intent.action.MEDIA_SCANNER_SCAN_FILE',
    '-d', "file:///sdcard/Pictures/$bn") | Out-Null
  # 相册索引是异步的：push 完条目会先以 width=NULL 出现，MediaProvider 解析出宽高
  # 之前选图器看不到这张、或者点不中它。不等到宽高落地就开选图器，点到的是上一张
  # 已删的幽灵条目，App 拿不到选择，识别流程根本不会启动 —— 看上去和「识别返回空」
  # 一模一样。所以这里必须轮询到宽高有效再往下走。
  $indexed = $false
  for ($i = 0; $i -lt 25; $i++) {
    $rows = (Invoke-Adb @('shell', 'content', 'query', '--uri',
        'content://media/external/images/media', '--projection', '_id:_display_name:width')) -join "`n"
    $line = ($rows -split "`n" | Where-Object { $_ -like "*$bn*" })
    if ($line -and $line -notmatch 'width=NULL') { $indexed = $true; break }
    Start-Sleep -Milliseconds 600
  }
  if (-not $indexed) {
    Write-Host "  ! 相册索引 15 秒内没完成：$bn" -ForegroundColor Yellow
  }
  # 选图器自己有本地增量同步库：条目 id 被复用（删一张 push 一张永远拿到同一个 id）
  # 时它会继续指向已删的旧行，网格里就留一个点不中的空格子。每张换图前清一次它的
  # 数据，让它全量重查，代价约 1 秒。
  Invoke-Adb @('shell', 'pm', 'clear', 'com.google.android.photopicker') | Out-Null
  Start-Sleep -Milliseconds 800
}

# 检查配图页是一张长列表，一屏只放得下四五张卡；dump 只给屏内节点，所以只抓一屏会
# 少算步骤（B1 原图 6 步、第一屏只拿到 5 步）。这里滚到底把步骤号并起来，只增不减。
function Collect-Steps {
  param([string]$FirstXml, [int]$MaxRounds = 12)
  # 用 string 键：OrderedDictionary 的 int 索引器是按位置取，键一多就"index 越界"
  $acc = @{}
  $xml = $FirstXml
  $round = 0
  while ($true) {
    $m = Measure-Result $xml
    $before = $acc.Count
    foreach ($st in $m.Steps) {
      $k = "$($st.N)"
      if (-not $acc.ContainsKey($k)) { $acc[$k] = $st.Text }
    }
    if ($acc.Count -eq $before) { break }
    if ($round -ge $MaxRounds) { break }
    Invoke-Adb @('shell', 'input', 'swipe', '540', '1700', '540', '800', '400') | Out-Null
    Start-Sleep -Milliseconds 800
    $xml = Get-UiXml
    $round++
  }
  return $acc
}

# 编辑页的输入框值在节点的 text 属性里，而且一屏放不下整页，滚一遍收集去重。
function Collect-EditTexts {
  param([int]$MaxRounds = 7)
  $seen = New-Object System.Collections.ArrayList
  $round = 0
  while ($true) {
    $xml = Get-UiXml
    $before = $seen.Count
    foreach ($m in [regex]::Matches($xml, 'text="([^"]+)"')) {
      $v = $m.Groups[1].Value.Trim()
      if ($v -ne '' -and -not $seen.Contains($v)) { [void]$seen.Add($v) }
    }
    # 滚动动画没走完时 dump 到的是旧帧，计数不变就 break 会漏掉下面几屏的步骤文本
    # （A1 只抓到菜名就是这么来的）。所以至少滚三轮再允许收工，每轮多等一点。
    if ($seen.Count -eq $before -and $round -ge 3) { break }
    if ($round -ge $MaxRounds) { break }
    Invoke-Adb @('shell', 'input', 'swipe', '540', '1800', '540', '700', '400') | Out-Null
    Start-Sleep -Milliseconds 1200
    $round++
  }
  return $seen
}
# 注意：卡片 desc 是「无图 / 第 1 步 / 正文」这种多行串，只取第一行会丢掉步骤号，
# 所以这里按 &#10; 切行，再逐行找「第 N 步」，正文取它的下一行。
function Measure-Result {
  param([string]$Xml)
  $descs = @()
  foreach ($m in [regex]::Matches($Xml, '<node[^>]*>')) {
    $d = [regex]::Match($m.Value, 'content-desc="([^"]*)"').Groups[1].Value
    if ($d -ne '') { $descs += $d }
  }
  $steps = @()
  $coverHasImage = $false
  $coverSeen = $false
  foreach ($d in $descs) {
    $lines = $d -split '&#10;'
    for ($i = 0; $i -lt $lines.Count; $i++) {
      if ($lines[$i] -match '^第\s*(\d+)\s*步$') {
        $body = ''
        if ($i + 1 -lt $lines.Count) { $body = $lines[$i + 1] }
        $steps += [pscustomobject]@{ N = [int]$Matches[1]; Text = $body }
      }
      if ($lines[$i] -eq '封面') {
        $coverSeen = $true
        if (-not ($lines -contains '无图')) { $coverHasImage = $true }
      }
    }
  }
  $steps = $steps | Sort-Object N -Unique
  return [pscustomobject]@{
    StepCount = @($steps).Count
    StepNumbers = (@($steps) | ForEach-Object { $_.N }) -join ','
    StepTexts = (@($steps) | ForEach-Object { "$($_.N):$($_.Text)" }) -join ' || '
    HasCover = $coverSeen
    CoverHasImage = $coverHasImage
    Steps = $steps
    EmptyStateHint = (($descs | Where-Object { $_ -match '没截到|没有可用|只截到' }) -join ' | ')
    DescCount = $descs.Count
  }
}

$samples = Get-ChildItem -LiteralPath $SamplesDir -Filter *.png | Sort-Object Name
if ($Only.Count -gt 0) {
  $samples = $samples | Where-Object {
    $base = $_.BaseName
    @($Only | Where-Object { $base -like "*$_*" }).Count -gt 0
  }
}
if ($samples.Count -eq 0) { throw "样本目录里没有匹配的 png：$SamplesDir" }

Write-Host "样本 $($samples.Count) 张 → $OutDir"

$started = $false
$rows = @()
foreach ($s in $samples) {
  $n = [IO.Path]::GetFileNameWithoutExtension($s.Name)
  Write-Host "`n=== $n ==="
  $row = [pscustomobject]@{
    Name = $n; Status = 'fail'; ReviewPage = ''; StepCount = 0; StepNumbers = ''
    CoverHasImage = $false; EmptyStateHint = ''; TextCount = 0; EditTexts = ''
    Seconds = 0; Error = ''; StepTexts = ''
  }
  $sw = [Diagnostics.Stopwatch]::StartNew()
  try {
    Push-Sample $s.FullName
    if (-not $started) { Reset-App; $started = $true }
    else {
      # 回到首页：识别完已经在编辑页，用底栏「菜谱」兜底
      if (-not (Test-Desc -Prefix '我的食谱' -TimeoutSeconds 2)) {
        if (Test-Desc -Prefix '菜谱' -TimeoutSeconds 2) { Tap-Desc '菜谱' }
        else { Reset-App }
      }
    }
    Wait-Desc -Prefix '我的食谱' -TimeoutSeconds 10 | Out-Null

    # 进番茄牛腩汤 → 编辑。首页卡片有滚动动画，偶发点不中（点了还停在首页），
    # 所以最多重试三次；卡在详情页就按返回回列表。
    $entered = $false
    for ($try = 0; $try -lt 3; $try++) {
      try { Tap-DescLike '番茄牛腩汤' } catch { }
      Start-Sleep -Milliseconds 600
      if (Test-Desc -Prefix '编辑菜谱' -TimeoutSeconds 3) { $entered = $true; break }
      if (Test-Desc -Prefix '编辑' -TimeoutSeconds 3) {
        try { Tap-Desc '编辑' } catch { }
        if (Test-Desc -Prefix '编辑菜谱' -TimeoutSeconds 6) { $entered = $true; break }
      }
      if (Test-Desc -Prefix '返回' -TimeoutSeconds 2) {
        try { Tap-Desc '返回' } catch { }
        Start-Sleep -Milliseconds 600
      }
    }
    if (-not $entered) { Wait-Desc -Prefix '编辑菜谱' -TimeoutSeconds 8 | Out-Null }

    Tap-Desc '从图片识别菜谱'
    Wait-Desc -Prefix 'Photo taken' -TimeoutSeconds 15 | Out-Null
    # 选图器网格里可能混着已删条目留下的空格子，点它 picker 不回任何结果，App 的
    # 选图 await 就永远挂着 —— 看起来和「识别返回空」一模一样，2026-12-09 的
    # A4/A5/A7/A8 全栽在这上面。所以点完要验：App 打出 `ocr pick:` 才算选上，
    # 没反应就换下一格，最多试三格。
    $picked = $false
    $xml = Get-UiXml
    for ($idx = 0; $idx -lt 3; $idx++) {
      if ($idx -gt 0) {
        if (-not (Test-Desc -Prefix 'Photo taken' -TimeoutSeconds 1)) {
          Tap-Desc '从图片识别菜谱'
          try { Wait-Desc -Prefix 'Photo taken' -TimeoutSeconds 15 | Out-Null } catch { break }
        }
        $xml = Get-UiXml
      }
      Invoke-Adb @('shell', 'logcat', '-c') | Out-Null
      try { Tap-PhotoTile -Xml $xml -Index $idx } catch { break }
      for ($w = 0; $w -lt 14; $w++) {
        Start-Sleep -Milliseconds 500
        if (Test-OcrPicked) { $picked = $true; break }
      }
      if ($picked) { break }
      Write-Host "  ! 第 $($idx + 1) 格没选上，换下一格" -ForegroundColor Yellow
    }
    if (-not $picked) { Write-Host "  ! 三格都没选上，这一张的结果不可信" -ForegroundColor Yellow }

    # 只有裁出至少一张图（封面或步骤图）才会 push「检查配图」。纯文字截图直接回编辑页
    # （recipe_edit_page 那句 `if (crops.any(...) || coverBox[0] != null)`），所以这里软等：
    # 等到了就数步骤卡，等不到就当作"没有图可检查"，照样去编辑页取文字。
    # 超长图（B7 三屏拼接）识别本身就要 130 秒以上，60 秒的等待会把「还在识别」
    # 误判成「没裁出配图」，接着等编辑页又必然超时。
    $review = $null
    try { $review = Wait-Desc -Prefix '检查配图' -TimeoutSeconds 240 } catch { }

    if ($review) {
      Start-Sleep -Milliseconds 500
      $xml = Get-UiXml
      Set-Content -LiteralPath (Join-Path $OutDir "$n.xml") -Value $xml -Encoding utf8NoBOM
      Shot (Join-Path $OutDir "$n.png")
      $all = Collect-Steps -FirstXml $xml
      $m = Measure-Result $xml
      $row.ReviewPage = 'yes'
      $row.StepCount = $all.Count
      $row.StepNumbers = (@($all.Keys) | Sort-Object { [int]$_ }) -join ','
      $row.CoverHasImage = $m.CoverHasImage
      $row.EmptyStateHint = $m.EmptyStateHint
      $row.StepTexts = (@($all.Keys) | Sort-Object { [int]$_ } | ForEach-Object { "$($_):$($all[$_])" }) -join ' || '
      Write-Host ("  检查配图：步骤 $($all.Count) 个 [#$($row.StepNumbers)]  封面有图=$($m.CoverHasImage)")
      if ($m.EmptyStateHint -ne '') { Write-Host ("  空态提示: " + $m.EmptyStateHint) }
      foreach ($k in (@($all.Keys) | Sort-Object { [int]$_ })) { Write-Host ("    $k. " + $all[$k]) }
      Tap-Desc '完成'
    } else {
      $row.ReviewPage = 'no'
      Write-Host "  没进检查配图（这张图里没裁出配图）"
    }
    Wait-Desc -Prefix '编辑菜谱' -TimeoutSeconds 12 | Out-Null

    # 识别结果落在编辑页的输入框里，值写在节点的 text 属性（不是 content-desc）。
    # 一屏放不下整页，滚一遍把所有框的值捞出来 —— 这是纯文字截图唯一的判据来源。
    $blocks = Collect-EditTexts
    $row.EditTexts = ($blocks -join ' || ')
    $row.TextCount = $blocks.Count
    Shot (Join-Path $OutDir "$n-edit.png")
    Write-Host ("  编辑页文本块 $($blocks.Count) 个：")
    foreach ($b in $blocks) { Write-Host ("    · " + ($b -replace '&#10;', ' / ')) }
    if ($review -or $blocks.Count -gt 2) { $row.Status = 'ok' }
    # 收尾必须"脏数据归零"：点「返回 → 丢弃」那条链依赖对话框文案，A2/A3/A5 就是漏在
    # 这一步，把 A4 的结果带到了下一张。直接强停重开，未保存的改动一定丢。
    if (-not $KeepApp) { Reset-App }
  } catch {
    $row.Error = $_.Exception.Message
    Write-Host ("  失败：" + ($_.Exception.Message -replace "`n", ' '))
    try {
      Shot (Join-Path $OutDir "$n-fail.png")
      Set-Content -LiteralPath (Join-Path $OutDir "$n-fail.xml") -Value (Get-UiXml) -Encoding utf8NoBOM
    } catch { }
    if (-not $KeepApp) { try { Reset-App } catch { } }
  }
  $sw.Stop()
  $row.Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1)
  $rows += $row
}

$csv = Join-Path $OutDir 'result.csv'
$rows | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding utf8
Move-Gallery -Restore
Write-Host "`n汇总：$csv"
$rows | Format-Table Name, Status, ReviewPage, StepCount, CoverHasImage, TextCount, Seconds -AutoSize
