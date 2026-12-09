# 只解析、不跑机：把 ocr-stress.ps1 存下来的检查配图页语义树重新算一遍。
# 改度量口径时用它复算，不必再花一个多小时重跑模拟器。
#   pwsh -NoProfile -File .\ocr-stress-analyze.ps1 -Dir D:\toolchains\ocr-stress\run
param(
  [string]$Dir = 'D:\toolchains\ocr-stress\run'
)

$ErrorActionPreference = 'Stop'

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
    CoverSeen = $coverSeen
    CoverHasImage = $coverHasImage
    Steps = $steps
    EmptyStateHint = (($descs | Where-Object { $_ -match '没截到|没有可用|只截到' }) -join ' | ')
    PageTitle = (($descs | Where-Object { $_ -match '检查配图|编辑菜谱|我的食谱' }) -join ' | ')
  }
}

$files = Get-ChildItem -LiteralPath $Dir -Filter *.xml | Sort-Object Name
if ($files.Count -eq 0) { throw "没有 xml：$Dir" }

$rows = @()
foreach ($f in $files) {
  if ($f.Name -like '*-fail.xml') { continue }
  $xml = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8
  $m = Measure-Result $xml
  $rows += [pscustomobject]@{
    Name          = [IO.Path]::GetFileNameWithoutExtension($f.Name)
    Page          = $m.PageTitle
    Steps         = $m.StepCount
    Numbers       = $m.StepNumbers
    Cover         = if ($m.CoverHasImage) { 'has' } elseif ($m.CoverSeen) { 'empty' } else { '-' }
    EmptyHint     = if ($m.EmptyStateHint -ne '') { 'yes' } else { '' }
    Texts         = $m.StepTexts
  }
  Write-Host ("--- $($f.BaseName)  页=$($m.PageTitle)  步骤=$($m.StepCount) [#$($m.StepNumbers)]  封面=$($m.CoverHasImage)")
  foreach ($st in $m.Steps) { Write-Host ("    $($st.N). $($st.Text)") }
}

$rows | Format-Table Name, Steps, Numbers, Cover, EmptyHint -AutoSize
$csv = Join-Path $Dir 'parsed.csv'
$rows | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding utf8
Write-Host "`n写出：$csv"
