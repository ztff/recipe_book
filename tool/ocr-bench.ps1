# 识别压测的批量入口 —— 不走界面，直接把图喂给 OcrEngine。
#
# 界面那条路一张要 dump 二十来次，一次两秒多，单张百秒里六成在等界面。
# 这里让 App 在启动时读队列，跑完识别 + 解析就退出，单张只剩下识别时间。
#
# 前提：APK 是测试包（包名 com.yg.recipe_book.test），且已用 RECIPE_TEST_APP=1 构建。
# 用法：
#   pwsh -NoProfile -File tool\ocr-bench.ps1
#   pwsh -NoProfile -File tool\ocr-bench.ps1 -Only A5,B7
#   pwsh -NoProfile -File tool\ocr-bench.ps1 -WaitSeconds 600
param(
  [string]$Adb = 'D:\toolchains\android-sdk\platform-tools\adb.exe',
  [string]$SamplesDir = 'D:\toolchains\ocr-stress\samples',
  [string]$OutDir = '',
  [string[]]$Only = @(),
  [string]$Package = 'com.yg.recipe_book.test',
  [int]$WaitSeconds = 900
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$OutputEncoding = [Text.Encoding]::UTF8

if (-not (Test-Path -LiteralPath $Adb)) { throw "找不到 adb：$Adb" }
if (-not (Test-Path -LiteralPath $SamplesDir)) { throw "找不到样本目录：$SamplesDir" }

if ([string]::IsNullOrWhiteSpace($OutDir)) {
  $stamp = Get-Date -Format 'MMdd-HHmmss'
  $OutDir = Join-Path 'D:\toolchains\ocr-stress' "bench-$stamp"
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# App 的 getExternalStorageDirectory() 就是这里，adb 有权限直接读写。
$remote = "/sdcard/Android/data/$Package/files/ocr_bench"
$remoteInput = "$remote/input"

& $Adb shell "mkdir -p $remoteInput" | Out-Null

# 挑样本：-Only 按名字前缀匹配（A5 / B7 都行）
$all = Get-ChildItem -LiteralPath $SamplesDir -Filter *.png | Sort-Object Name
if ($Only.Count -gt 0) {
  $all = $all | Where-Object {
    $n = $_.BaseName
    $hit = $false
    foreach ($k in $Only) { if ($n -like "$k*") { $hit = $true } }
    $hit
  }
}
if ($all.Count -eq 0) { throw '没有匹配到样本' }

Write-Host ("样本 " + $all.Count + " 张 → " + $OutDir)

# 先清掉上一轮的队列和结果，免得跑出上一轮的旧数据
& $Adb shell "rm -f $remote/queue.txt $remote/result.json $remote/done.txt" | Out-Null

$queueLines = New-Object System.Collections.Generic.List[string]
foreach ($f in $all) {
  $devPath = "$remoteInput/" + $f.Name
  # push 会覆盖同名文件，样本改过也能拿到最新的
  & $Adb push $f.FullName $devPath | Out-Null
  if ($LASTEXITCODE -ne 0) { throw ("push 失败：" + $f.Name) }
  $queueLines.Add($devPath)
  Write-Host ("  pushed " + $f.Name)
}

$queueLocal = Join-Path $OutDir 'queue.txt'
[IO.File]::WriteAllLines($queueLocal, $queueLines, (New-Object Text.UTF8Encoding($false)))
& $Adb push $queueLocal "$remote/queue.txt" | Out-Null

# 测试包的 applicationId 带了 .test 后缀，但 Activity 类还在 com.yg.recipe_book 下面，
# 按包名拼 .MainActivity 会报 Activity 不存在，得问系统要真实组件名。
$component = ((& $Adb shell "cmd package resolve-activity --brief $Package") | Select-Object -Last 1).Trim()
if (-not $component -or $component -notmatch '/') {
  $component = "$Package/com.yg.recipe_book.MainActivity"
}

& $Adb shell "am force-stop $Package" | Out-Null
Start-Sleep -Milliseconds 300

$sw = [Diagnostics.Stopwatch]::StartNew()
& $Adb shell "am start -n $component" | Out-Null

# 等 done.txt。App 跑完自己写这个文件再退出。
$done = $false
$deadline = (Get-Date).AddSeconds($WaitSeconds)
while ((Get-Date) -lt $deadline) {
  Start-Sleep -Milliseconds 1500
  $txt = (& $Adb shell "cat $remote/done.txt 2>/dev/null") -join ''
  if ($txt -and $txt -notmatch 'No such file') {
    $done = $true
    Write-Host ("完成：" + $txt.Trim())
    break
  }
}
$sw.Stop()
if (-not $done) {
  Write-Warning ("等了 " + $WaitSeconds + " 秒还没跑完，拉当前 result.json 看看")
}

$resultRemote = "$remote/result.json"
$resultLocal = Join-Path $OutDir 'result.json'
& $Adb pull $resultRemote $resultLocal | Out-Null

if (Test-Path -LiteralPath $resultLocal) {
  $data = Get-Content -LiteralPath $resultLocal -Raw -Encoding utf8 | ConvertFrom-Json
  Write-Host ''
  Write-Host ("{0,-28} {1,6} {2,7} {3,6} {4,6}" -f '样本', '耗时s', '行数', '步骤', '用料')
  Write-Host ('-' * 62)
  foreach ($it in $data.items) {
    if ($it.ok) {
      $steps = 0; $ings = 0
      if ($it.recipe) {
        if ($it.recipe.steps) { $steps = $it.recipe.steps.Count }
        if ($it.recipe.ingredients) { $ings = $it.recipe.ingredients.Count }
      }
      Write-Host ("{0,-28} {1,6:N1} {2,7} {3,6} {4,6}" -f $it.image, $it.seconds, $it.lineCount, $steps, $ings)
    } else {
      Write-Host ("{0,-28} {1,6:N1} {2,7}" -f $it.image, $it.seconds, ('FAIL ' + $it.error))
    }
  }
  Write-Host ('-' * 62)
  Write-Host ("总耗时 " + $sw.Elapsed.TotalSeconds.ToString('N1') + " 秒（含推图、启动）")
} else {
  Write-Warning '没拉到 result.json'
}

# 顺手把这一轮的原始行留档拉回来，出问题时能对得上
$rawOut = Join-Path $OutDir 'ocr_raw'
New-Item -ItemType Directory -Force -Path $rawOut | Out-Null
$listing = & $Adb shell "ls -t /sdcard/Android/data/$Package/files/ocr_raw 2>/dev/null" 
$listing = @($listing) | Where-Object { $_ -match '\.json$' } | Select-Object -First $all.Count
foreach ($n in $listing) {
  $n = $n.Trim()
  if ($n) { & $Adb pull "/sdcard/Android/data/$Package/files/ocr_raw/$n" (Join-Path $rawOut $n) 2>$null | Out-Null }
}
Write-Host ("原始行留档 " + @($listing).Count + " 份 → " + $rawOut)

# 跑完必须把队列清掉（B21）。
#
# 留着 queue.txt 的话，下一次**手动**打开 App（做界面验证、跑巡检）会被批量入口
# 直接接管：界面根本起不来，dump 出来是空的，看上去像「App 崩了」或者「等了 8 秒
# 没见到『菜谱』」。1.9.98 那次排查就绕在这上面，最后发现是队列没清。
# done.txt 一起删，免得下一轮轮询误判成「已经跑完」。
& $Adb shell "rm -f $remote/queue.txt $remote/done.txt" | Out-Null
