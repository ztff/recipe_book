# 把真机留下的识别原始行（OcrRawStore 的 json）归档成测试 fixture。
#
# 用法：
#   pwsh -File tool/build-ocr-fixtures.ps1 `
#        -RawDir D:\toolchains\ocr-stress\raw198 `
#        -LogPath D:\toolchains\ocr-stress\run198\run-all.log `
#        -OutDir  test\fixtures\ocr `
#        -MinVersion 1.9.98
#
# 配对依据：压测脚本按样本顺序一张张跑，App 每跑一张就在 ocr_raw 里落一份 json，
# 所以「按 savedAt 排序的 json」与「log 里 === 样本 === 的出现顺序」一一对应。
# 另外用宽高再校验一次，对不上就报错不写文件 —— 宁可少归档，不要错归档。

param(
  [Parameter(Mandatory = $true)][string]$RawDir,
  [Parameter(Mandatory = $true)][string]$LogPath,
  [string]$OutDir = 'test\fixtures\ocr',
  [string]$SamplesDir = 'D:\toolchains\ocr-stress\samples',
  [string]$MinVersion = ''
)

$ErrorActionPreference = 'Stop'

# 样本名 → 尺寸
$sizes = @{}
Add-Type -AssemblyName System.Drawing
foreach ($f in Get-ChildItem $SamplesDir -Filter '*.png') {
  $img = [System.Drawing.Image]::FromFile($f.FullName)
  $sizes[$f.BaseName] = "$($img.Width)x$($img.Height)"
  $img.Dispose()
}

# log 里的样本顺序
$order = @()
foreach ($line in Get-Content $LogPath -Encoding utf8) {
  if ($line -match '^===\s*(.+?)\s*===\s*$') { $order += $Matches[1] }
}
if ($order.Count -eq 0) { throw "log 里没找到样本名：$LogPath" }

# json 按 savedAt 排序，只留目标版本
$raws = Get-ChildItem $RawDir -Recurse -Filter 'ocr_*.json' | ForEach-Object {
  $j = Get-Content $_.FullName -Raw -Encoding utf8 | ConvertFrom-Json
  [pscustomobject]@{
    File    = $_
    SavedAt = [datetime]$j.savedAt
    Version = [string]$j.appVersion
    Width   = [int]$j.width
    Height  = [int]$j.height
    Lines   = @($j.lines).Count
  }
} | Sort-Object SavedAt

if ($MinVersion) {
  $raws = $raws | Where-Object { $_.Version -and ([version]($_.Version.Split('+')[0]) -ge [version]$MinVersion) }
}
$raws = @($raws)

Write-Host ("样本 {0} 张，留档 {1} 份" -f $order.Count, $raws.Count)

if ($raws.Count -lt $order.Count) {
  Write-Warning "留档比样本少，只能配对前 $($raws.Count) 张（sample 顺序取 log）"
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# 配对策略：按「宽高」配对，不按 log 顺序。
# 理由：识别失败的样本不会产生留档（App 在 recognizeLayout 返回 null 时不落盘），
# 按顺序硬对会一路错位。尺寸在样本集合里基本唯一（B1/B3 同为 1080x1949，
# 按样本出现顺序排队消耗即可）。宽高对不上的留档直接跳过，不猜。
$bySize = @{}
foreach ($name in $order) {
  $s = $sizes[$name]
  if (-not $s) { Write-Warning "样本 $name 的图片不在 $SamplesDir，跳过"; continue }
  if (-not $bySize.ContainsKey($s)) { $bySize[$s] = [System.Collections.Generic.Queue[string]]::new() }
  $bySize[$s].Enqueue($name)
}

$ok = 0
$missing = @($order)
foreach ($r in $raws) {
  $key = "$($r.Width)x$($r.Height)"
  if (-not $bySize.ContainsKey($key) -or $bySize[$key].Count -eq 0) {
    Write-Host ("  － 跳过无主留档 {0}（{1}）" -f $r.File.Name, $key)
    continue
  }
  $name = $bySize[$key].Dequeue()
  Copy-Item $r.File.FullName (Join-Path $OutDir "$name.json") -Force
  $missing = $missing | Where-Object { $_ -ne $name }
  $ok++
  Write-Host ("  {0,-34} {1,10}  {2} 行  {3}" -f $name, $key, $r.Lines, $r.Version)
}

Write-Host ("归档 {0} 张 → {1}" -f $ok, $OutDir)
if ($missing.Count -gt 0) {
  Write-Warning ("这些样本没有留档（识别可能返回了空）：{0}" -f ($missing -join '、'))
  exit 1
}
