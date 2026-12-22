# 135% 巡检：一页页截图，最后拼成一张总览图。
#
# 背景与判据见 docs/135-check.md；这里只管"把每一页拍下来"。
# 用法（在仓库根目录或任意目录都行）：
#   pwsh -NoProfile -File .\tool\sweep-135.ps1
#   pwsh -NoProfile -File .\tool\sweep-135.ps1 -OutDir D:\toolchains\sweep135\1.9.67

param(
  [string]$OutDir = '',
  [string]$Adb = 'D:\toolchains\android-sdk\platform-tools\adb.exe',
  [string]$Package = 'com.yg.recipe_book.test',
  # 图库还没准备好时，用这个开关跳过裁切页 / 检查配图两页（其余页照拍）
  [switch]$SkipCropPages,
  # 0 = 一口气拍全（1.9.82 及以前的行为）；1–4 = 只拍一段，见下面的说明
  [int]$Stage = 0,
  # 开拍前把主题固定成「葱油橙 + 不跟随壁纸取色」（1.9.126 · U20z 之后才能自动做，
  # 见 docs/135-check.md §前提 4）
  [switch]$Seed,
  # 明暗（1.9.127 起可自动切）：'dark' 是历史默认；'light' 会先在外观页点「浅色」，
  # 并把默认输出目录加上 -light 后缀，免得和深色那一轮互相覆盖。
  # 只在 Stage 0 / 1 生效——主题切换要经过设置页，其余段是直接跳子页的。
  [ValidateSet('dark', 'light')]
  [string]$Theme = 'dark',
  # 抽屉末项离屏底多少像素以内算"贴着屏底"。默认 60：135% 下正常抽屉留 120–260px，
  # 真的漏到屏外时 bottom 会等于屏高。调大到 300 可以当"反向验证"用（§34）
  [int]$ClipMargin = 60,
  # 掉线自动恢复用：模拟器路径、AVD 名、设备序列号（1.9.127 A8 第十二批）
  [string]$Emulator = 'D:\toolchains\android-sdk\emulator\emulator.exe',
  [string]$Avd = 'recipe_light',
  [string]$Serial = 'emulator-5554',
  # 自动重启后允许该段最多重跑几次
  [int]$StageRetries = 4
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

# 掉线时 adb 的报错长得不一样：qemu 直接消失给 "no devices/emulators found"，
# 连接被掐断给 "error: closed"，半死状态给 "device offline"（A8 第十二批实测三种都见过）。
$script:offlinePattern = 'device offline|no devices/emulators found|device .* not found|error: closed|cannot connect|connection reset|protocol fault'

if (-not (Test-Path -LiteralPath $Adb)) { throw "找不到 adb：$Adb" }
if ($OutDir -eq '') {
  $suffix = if ($Theme -eq 'light') { '-light' } else { '' }
  $OutDir = Join-Path 'D:\toolchains\sweep135' ((Get-Date -Format 'MMdd-HHmm') + $suffix)
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function Invoke-Adb {
  param([string[]]$Command)
  $out = & $Adb @Command 2>&1
  if ($LASTEXITCODE -ne 0) {
    $msg = ($out -join ' ')
    # 1.9.127 A8 第十二批：这台 swiftshader 模拟器跑十几张截图就会整个 qemu 消失
    # （adb 变 offline / no devices）。以前只能人工重启再补段，今天一小时踩了两次。
    # 现在就地重启，然后抛"本段重跑"——由 Invoke-Stage 接住。
    if ($msg -match $script:offlinePattern) {
      Initialize-Emulator
      throw ("模拟器掉线已自动重启，App 回到首页，本段需要重跑（" + ($Command -join ' ') + '）')
    }
    throw ("adb " + ($Command -join ' ') + ' 失败：' + $msg)
  }
  return $out
}

# 重启 AVD 并拉起 App。只用裸 adb（不走 Invoke-Adb，否则掉线判定会递归）。
#
# 两个坑（1.9.127 A8 第十二批实测出来的）：
# 1. `adb emu kill` 是异步的，命令回 OK 之后 `adb devices` 还会显示它十几秒。这时
#    直接 `am start` 会在"正在关机的机器"上成功，紧接着下一条命令就 error: closed。
# 2. 旧 qemu 没退干净时新实例起不来（5554 被占），表现为"已开机"然后立刻又掉线。
# 所以顺序必须是：让它先从列表消失 → 再清残留进程 → 再启动 → 严格确认
# `get-state=device` 且 `boot_completed=1` 两个都成立。
function Initialize-Emulator {
  $script:emulatorRestarts++
  $script:emuRestarted = $true
  Write-Host ("  模拟器掉线 → 第 " + $script:emulatorRestarts + " 次自动重启（AVD " + $Avd + "）")
  if (-not (Test-Path -LiteralPath $Emulator)) { throw ('找不到 emulator：' + $Emulator) }

  & $Adb start-server 2>&1 | Out-Null
  # 1) 直接按命令行杀掉这个 AVD 的进程。`adb emu kill` 是异步的——它回 OK 之后
  #    devices 里还会挂十几秒，这段窗口里 am start / 截图都会"成功在正在关机的机器上"，
  #    紧接着就 error: closed（第十二批前两次演练就是这么绕回原地的）。
  $procName = @('qemu-system-x86_64.exe', 'emulator.exe', 'emulator-headless.exe')
  $stale = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
      $procName -contains $_.Name -and $_.CommandLine -and $_.CommandLine -like ('*' + $Avd + '*')
    })
  foreach ($p in $stale) {
    Write-Host ("  结束残留进程 " + $p.ProcessId + "（" + $p.Name + "）")
    Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
  }

  # 2) 清 adb 连接，等 5554 从列表里真的消失
  & $Adb kill-server 2>&1 | Out-Null
  Start-Sleep -Seconds 2
  & $Adb start-server 2>&1 | Out-Null
  $until = (Get-Date).AddSeconds(25)
  while ((Get-Date) -lt $until) {
    $devs = (& $Adb devices 2>&1) -join "`n"
    if ($devs -notmatch ($Serial + '\s')) { break }
    Start-Sleep -Seconds 2
  }

  # 3) 冷启动（-no-snapshot：崩溃后的快照可能已经坏了，加载它反而起不来）
  Start-Process -FilePath $Emulator -ArgumentList @(
    '-avd', $Avd, '-no-snapshot', '-no-boot-anim', '-gpu', 'swiftshader_indirect'
  ) -WindowStyle Minimized

  # 4) state=device 且 boot_completed=1 才算起来
  $until = (Get-Date).AddSeconds(300)
  $ready = $false
  while ((Get-Date) -lt $until) {
    Start-Sleep -Seconds 5
    $state = (((& $Adb -s $Serial get-state 2>&1) -join '')).Trim()
    if ($state -ne 'device') { continue }
    $boot = (((& $Adb -s $Serial shell getprop sys.boot_completed 2>&1) -join '')).Trim()
    if ($boot -eq '1') { $ready = $true; break }
  }
  if (-not $ready) { throw '模拟器重启后 300 秒仍没就绪' }
  Write-Host '  模拟器已就绪'
  Start-Sleep -Seconds 4   # 开机那一刻 uiautomator 还没注册

  # 5) 拉起 App（重跑的段自己还会 Start-App 再退到首页，这里只保证进程在）
  & $Adb -s $Serial shell am start -n ($Package + '/com.yg.recipe_book.MainActivity') 2>&1 | Out-Null
  Start-Sleep -Seconds 10
}

# 段级重跑：掉线重启后页面已回首页，原命令的结果不可信，只能整段再来。
# 只对"因为模拟器重启而中断"重跑，真正的脚本错误照旧抛出去。
function Invoke-Stage {
  param([string]$Name, [scriptblock]$Body)
  for ($try = 1; $try -le $StageRetries; $try++) {
    try {
      & $Body
      return
    } catch {
      if ($script:emuRestarted -and $try -lt $StageRetries) {
        Write-Host ("  " + $Name + " 因模拟器重启中断，第 " + ($try + 1) + " 次重跑这一段")
        $script:emuRestarted = $false
        continue
      }
      throw
    }
  }
}

function Get-UiXml {
  # 不认 uiautomator 的退出码：这台模拟器上 dump 明明成功（输出「UI hierchary
  # dumped」）却返回 1，1.9.83 之前每次都会被当成"页面对不上"直接判失败。
  # 现在只看拿回来的 xml 里有没有 <hierarchy>。
  & $Adb shell uiautomator dump /sdcard/sweep.xml 2>&1 | Out-Null
  $xml = (& $Adb shell cat /sdcard/sweep.xml 2>&1) -join "`n"
  if ($xml -notmatch '<hierarchy') {
    # 掉线时 dump 拿回来的是 adb 的报错文字，同样走"重启 + 本段重跑"。
    if ($xml -match $script:offlinePattern) {
      Initialize-Emulator
      throw '模拟器掉线已自动重启，App 回到首页，本段需要重跑（uiautomator）'
    }
    throw ("uiautomator 没拿到界面：`n" + $xml)
  }
  return $xml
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

# 1.9.127 起有些位置会随状态换文案（排序页那颗按钮：默认顺序叫「已经是默认顺序」，
# 改过顺序才叫「恢复默认顺序」）。等一个固定的词会在另一种状态下永远等不到，
# 所以给一个"任选其一"的版本。
function Wait-AnyDesc {
  param([string[]]$Needles, [int]$TimeoutSeconds = 10)
  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  while ((Get-Date) -lt $deadline) {
    $xml = Get-UiXml
    foreach ($n in $Needles) {
      if ((Find-DescPoints -Xml $xml -Prefix $n).Count -gt 0) {
        return @{ Xml = $xml; Hit = $n }
      }
    }
    Start-Sleep -Milliseconds 400
  }
  throw ("等了 $TimeoutSeconds 秒也没见到「" + ($Needles -join ' / ') +
    "」，当前屏幕上的元素：`n" + ((Get-DescList (Get-UiXml)) -join ' / '))
}

# 「关于」这一行的 content-desc 是「其他\n关于\n版本…」，不以「关于」开头（分组名在前），
# 所以按"包含"找，点它所在那行的中心。
# 1.9.92：有多个节点都含同一个词时（外层分组 + 里面那行），点**面积最小的**那个。
# 取第一个匹配会点到外层容器，落点常常在两行之间的空隙里，页面纹丝不动。
function Tap-DescLike {
  param([string]$Needle)
  $xml = Get-UiXml
  $cands = @()
  foreach ($m in [regex]::Matches($xml, '<node[^>]*/?>')) {
    $node = $m.Value
    $desc = [regex]::Match($node, 'content-desc="([^"]*)"').Groups[1].Value
    if ($desc -eq '' -or -not $desc.Contains($Needle)) { continue }
    $b = [regex]::Match($node, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $b.Success) { continue }
    $x1 = [int]$b.Groups[1].Value; $y1 = [int]$b.Groups[2].Value
    $x2 = [int]$b.Groups[3].Value; $y2 = [int]$b.Groups[4].Value
    $cands += [pscustomobject]@{
      X = [int](($x1 + $x2) / 2)
      Y = [int](($y1 + $y2) / 2)
      Area = ($x2 - $x1) * ($y2 - $y1)
    }
  }
  if ($cands.Count -gt 0) {
    $p = ($cands | Sort-Object Area)[0]
    Invoke-Adb @('shell', 'input', 'tap', "$($p.X)", "$($p.Y)") | Out-Null
    Start-Sleep -Milliseconds 900
    return
  }
  throw ("没找到含「$Needle」的元素，当前屏幕：`n" + ((Get-DescList $xml) -join ' / '))
}

# 1.9.126：详情页必须进**有封面**的那道菜（封面那四层只有有图才拍得到），但不能再
# 写死菜名——以前固定点「葱油拌面」，只要这道菜不在列表里（改名、删除、换了种子数据）
# Stage 2 就抛错，连着两批只能人工补拍。
# 改成"挑第一张有封面的卡"：卡片 desc 形如「菜名\n时长 · 菜系\nN 人份」，没图的还会
# 带一句「还没拍照片」。按这两条筛，点面积最小的那个（卡片本体，不是外层网格），
# 点完验一下是不是真进了详情，没进就退回来换下一张。
function Tap-FirstCoveredCard {
  # 1.9.126 重写：播种数据的卡片 desc 里根本没有「N 人份」这一句（实测 dump 只有菜名），
  # 原来按「人份」筛等于永远筛不到；首屏又常常只有今日卡，列表卡还在视口外。
  # 现在按"版面"认：首页列表是通栏卡（宽 ≥ 700、高 ≥ 300、顶边不进搜索区），
  # 取最靠上的那一张点进去，验一下「返回」出现就算到位。
  # 名字沿用 Tap-FirstCoveredCard，是为了不动 Stage 2 的调用点和图注。
  $uiWords = @(
    '我的食谱', '记一道菜', '排序', '全部', '家常', '川菜', '粤菜', '湘菜', '江浙',
    '按标签筛选', '今天做', '换一个', '主食', '拍一张照片', '菜谱', '选菜', '统计', '设置'
  )
  for ($round = 0; $round -lt 4; $round++) {
    $xml = Get-UiXml
    $cands = @()
    foreach ($m in [regex]::Matches($xml, '<node[^>]*/?>')) {
      $node = $m.Value
      $desc = [regex]::Match($node, 'content-desc="([^"]*)"').Groups[1].Value
      $text = [regex]::Match($node, 'text="([^"]*)"').Groups[1].Value
      $label = if ($desc -ne '') { $desc } else { $text }
      if ($label -eq '') { continue }
      if ($uiWords -contains $label) { continue }
      $b = [regex]::Match($node, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
      if (-not $b.Success) { continue }
      $x1 = [int]$b.Groups[1].Value; $y1 = [int]$b.Groups[2].Value
      $x2 = [int]$b.Groups[3].Value; $y2 = [int]$b.Groups[4].Value
      if (($x2 - $x1) -lt 700) { continue }
      if (($y2 - $y1) -lt 300) { continue }
      if ($y1 -lt 700) { continue }
      $cands += [pscustomobject]@{
        X    = [int](($x1 + $x2) / 2)
        Y    = [int](($y1 + $y2) / 2)
        Top  = $y1
        Area = ($x2 - $x1) * ($y2 - $y1)
      }
    }
    if ($cands.Count -eq 0) {
      Invoke-Adb @('shell', 'input', 'swipe', '540', '1800', '540', '900', '300') | Out-Null
      Start-Sleep -Milliseconds 900
      continue
    }
    foreach ($p in ($cands | Sort-Object Top)) {
      Invoke-Adb @('shell', 'input', 'tap', "$($p.X)", "$($p.Y)") | Out-Null
      Start-Sleep -Milliseconds 1200
      if (@(Find-DescPoints -Xml (Get-UiXml) -Prefix '返回').Count -gt 0) { return }
      Invoke-Adb @('shell', 'input', 'keyevent', '4') | Out-Null
      Start-Sleep -Milliseconds 900
    }
    Invoke-Adb @('shell', 'input', 'swipe', '540', '1800', '540', '900', '300') | Out-Null
    Start-Sleep -Milliseconds 900
  }
  throw ('首页没点进任何一道菜，当前屏幕：`n' + ((Get-DescList (Get-UiXml)) -join ' / '))
}

# 首页第一张通栏卡的中心（判据与 Tap-FirstCoveredCard 同一套版面规则，只是不点）。
# 1.9.127 A8 第十一批要用它长按：长按菜单（card_actions）只有这一条路能打开。
function Get-FirstCardPoint {
  $uiWords = @(
    '我的食谱', '记一道菜', '排序', '全部', '家常', '川菜', '粤菜', '湘菜', '江浙',
    '按标签筛选', '今天做', '换一个', '主食', '拍一张照片', '菜谱', '选菜', '统计', '设置'
  )
  for ($round = 0; $round -lt 3; $round++) {
    $xml = Get-UiXml
    $best = $null
    foreach ($m in [regex]::Matches($xml, '<node[^>]*/?>')) {
      $node = $m.Value
      $desc = [regex]::Match($node, 'content-desc="([^"]*)"').Groups[1].Value
      $text = [regex]::Match($node, 'text="([^"]*)"').Groups[1].Value
      $label = if ($desc -ne '') { $desc } else { $text }
      if ($label -eq '' -or $uiWords -contains $label) { continue }
      $b = [regex]::Match($node, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
      if (-not $b.Success) { continue }
      $x1 = [int]$b.Groups[1].Value; $y1 = [int]$b.Groups[2].Value
      $x2 = [int]$b.Groups[3].Value; $y2 = [int]$b.Groups[4].Value
      if (($x2 - $x1) -lt 700) { continue }
      if (($y2 - $y1) -lt 300) { continue }
      if ($y1 -lt 700) { continue }
      if ($null -eq $best -or $y1 -lt $best.Top) {
        $best = [pscustomobject]@{
          X = [int](($x1 + $x2) / 2)
          Y = [int](($y1 + $y2) / 2)
          Top = $y1
        }
      }
    }
    if ($null -ne $best) { return $best }
    Invoke-Adb @('shell', 'input', 'swipe', '540', '1800', '540', '900', '300') | Out-Null
    Start-Sleep -Milliseconds 900
  }
  throw '首页没有通栏卡，长按菜单测不了'
}

# 1.9.96：Tap-DescLike 是"点一下就算数"——候选可能落在屏外的文字节点上，也可能落在
# 两行之间的空隙里，页面纹丝不动，一路等到 Wait-Desc 超时才报错，只能人工补拍。
# 「关于」这一行 1.9.93 / 1.9.94 / 1.9.95 三代都是这么补出来的。
# 这里把两件事拆开：候选先按"能不能点"筛，点完再按"进没进页面"验，不对就换下一个。
function Test-Desc {
  param([string]$Prefix, [int]$TimeoutSeconds = 4)
  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  while ((Get-Date) -lt $deadline) {
    try {
      # 转场中间 dump 偶尔整块失败，这一拍跳过就行
      if (@(Find-DescPoints -Xml (Get-UiXml) -Prefix $Prefix).Count -gt 0) { return $true }
    } catch { }
    Start-Sleep -Milliseconds 400
  }
  return $false
}

function Get-TapCandidates {
  param([string]$Xml, [string]$Needle)
  # 屏 1080×2400：状态栏以下、导航条以上才算能点。落在这两头的节点点了没有任何反应，
  # 而它们往往面积最小，正好被"面积最小优先"选中——这就是「关于」被点空的实际原因
  # （文字节点中心 y≈2004，已经贴着底栏了）。
  $lo = 260
  $hi = 2100
  $screenArea = 1080 * 2400
  $cands = @()
  foreach ($m in [regex]::Matches($Xml, '<node[^>]*/?>')) {
    $node = $m.Value
    $desc = [regex]::Match($node, 'content-desc="([^"]*)"').Groups[1].Value
    if ($desc -eq '' -or -not $desc.Contains($Needle)) { continue }
    $b = [regex]::Match($node, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $b.Success) { continue }
    $x1 = [int]$b.Groups[1].Value; $y1 = [int]$b.Groups[2].Value
    $x2 = [int]$b.Groups[3].Value; $y2 = [int]$b.Groups[4].Value
    $cy = [int](($y1 + $y2) / 2)
    if ($cy -lt $lo -or $cy -gt $hi) { continue }
    $area = ($x2 - $x1) * ($y2 - $y1)
    $cands += [pscustomobject]@{
      X    = [int](($x1 + $x2) / 2)
      Y    = $cy
      Area = $area
      # 盖住小半个屏的容器，中心多半落在两行之间，排到最后再试
      Huge = ($area -gt $screenArea * 0.25)
    }
  }
  # 先点"整行那一块"（这一行真正的可点区域），再退到行里的小节点
  return @($cands | Sort-Object @{ Expression = { if ($_.Huge) { 1 } else { 0 } } },
    @{ Expression = { - $_.Area } })
}

# 等页面滑稳：连续两次 dump 里含 $Needle 的节点 bounds 完全一致才算停。
function Wait-DescStable {
  param([string]$Needle, [int]$Tries = 6)
  $prev = ''
  for ($i = 0; $i -lt $Tries; $i++) {
    Start-Sleep -Milliseconds 350
    $cur = ''
    foreach ($m in [regex]::Matches((Get-UiXml), '<node[^>]*/?>')) {
      if (-not $m.Value.Contains($Needle)) { continue }
      $b = [regex]::Match($m.Value, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
      if ($b.Success) { $cur += ($b.Groups[0].Value + ';') }
    }
    if ($cur -ne '' -and $cur -eq $prev) { return }
    $prev = $cur
  }
}

function Tap-DescUntil {
  param([string]$Needle, [string]$Expect, [int]$WaitSeconds = 15, [int]$Rounds = 2)
  for ($r = 1; $r -le $Rounds; $r++) {
    $cands = Get-TapCandidates -Xml (Get-UiXml) -Needle $Needle
    if ($cands.Count -eq 0) {
      throw ("屏内找不到含「$Needle」的可点元素，当前屏幕：`n" +
        ((Get-DescList (Get-UiXml)) -join ' / '))
    }
    foreach ($p in $cands) {
      Invoke-Adb @('shell', 'input', 'tap', "$($p.X)", "$($p.Y)") | Out-Null
      Start-Sleep -Milliseconds 400
      if (Test-Desc -Prefix $Expect -TimeoutSeconds $WaitSeconds) { return }
      Write-Host ("    点 ($($p.X),$($p.Y)) 没进「$Expect」（面积 $($p.Area)），换下一个候选")
    }
    Start-Sleep -Milliseconds 500
  }
  throw ("试了 $Rounds 轮还是没进「$Expect」，当前屏幕：`n" +
    ((Get-DescList (Get-UiXml)) -join ' / '))
}

function Shot {
  param([string]$Name)
  $path = Join-Path $OutDir ($Name + '.png')
  # 1.9.83：从 exec-out 改成"先落到 /sdcard 再 pull"。
  # 这版模拟器（swiftshader）在连续拍八九张之后会把整个 qemu 带崩，adb 从 offline
  # 到进程消失都见过；exec-out 的二进制管道是已知的触发点之一，先换这条稳的写法。
  # 1.9.92：落点从 /sdcard 挪到 /data/local/tmp。根目录下的 png 会被 MediaStore
  # 收进图库，而第 4 段要靠 photopicker 里的**位置**取夹具图——截图一插到最前面，
  # 「第一张」就变成了刚拍的裁切页，识别出来的是界面本身（见 §62.4）。
  Invoke-Adb @('shell', 'screencap', '-p', '/data/local/tmp/sweep-shot.png') | Out-Null
  Invoke-Adb @('pull', '/data/local/tmp/sweep-shot.png', $path) | Out-Null
  if (-not (Test-Path -LiteralPath $path) -or (Get-Item -LiteralPath $path).Length -lt 1000) {
    throw "截图失败：$path"
  }
  Start-Sleep -Milliseconds 250
  return $path
}

function Back-To {
  param([string]$Expect)
  # 页面内返回箭头（不用 keyevent 4：连按两次会把 App 退到桌面）
  Tap-Desc '返回'
  Wait-Desc -Prefix $Expect | Out-Null
}

# 系统图库里第 N 张（从 0 数，按从上到下、从左到右）。photopicker 每格只给
# 「Photo taken on …」这种 desc，没有文件名，所以只能按位置点。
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

# 把仓库里的两张夹具推进图库：先推 16:9 的封面、再推竖版菜谱图，最后推的在
# photopicker 里排第一。裁切页取第二张、识别取第一张，靠的就是这个顺序。
function Push-Fixtures {
  $dir = Join-Path $PSScriptRoot 'fixtures'
  # 1.9.92：先删再推。覆盖同名文件时 MediaStore 往往不更新 date_added，
  # 图库排序就还按旧时间排，截图或旧图会插到前面；删掉重建才是新条目。
  foreach ($n in @('cover16x9.png', 'recipe-shot.png')) {
    Invoke-Adb @('shell', 'rm', '-f', "/sdcard/Pictures/$n") | Out-Null
  }
  Invoke-Adb @('shell', 'rm', '-f', '/sdcard/sweep-shot.png') | Out-Null
  Start-Sleep -Milliseconds 500
  foreach ($n in @('cover16x9.png', 'recipe-shot.png')) {
    $f = Join-Path $dir $n
    if (-not (Test-Path -LiteralPath $f)) { throw "缺夹具：$f" }
    Invoke-Adb @('push', $f, "/sdcard/Pictures/$n") | Out-Null
    Invoke-Adb @('shell', 'am', 'broadcast', '-a', 'android.intent.action.MEDIA_SCANNER_SCAN_FILE',
      '-d', "file:///sdcard/Pictures/$n") | Out-Null
    Start-Sleep -Milliseconds 600
  }
}

function Reset-App {
  # 选图器（photopicker）是另一个进程，App 被 force-stop 之后它还盖在最上面，
  # 所以先按一次返回把它撤掉，再强停两个包，最后重开 App。
  Invoke-Adb @('shell', 'input', 'keyevent', '4') | Out-Null
  Start-Sleep -Milliseconds 800
  Invoke-Adb @('shell', 'am', 'force-stop', $Package) | Out-Null
  Invoke-Adb @('shell', 'am', 'force-stop', 'com.google.android.photopicker') | Out-Null
  Invoke-Adb @('shell', 'monkey', '-p', $Package, '-c', 'android.intent.category.LAUNCHER', '1') | Out-Null
  Start-Sleep -Seconds 5
  Wait-Desc -Prefix '菜谱' | Out-Null
}

# ---------- 开拍 ----------

# 1.9.126 · U20z：把主题固定成「葱油橙 + 不跟随壁纸取色」。
#
# 这一步以前只能人工点：外观页十几行开关在 dump 里被合并成整页一条
# content-desc，脚本既定位不到「跟随壁纸取色」那一行；动态取色开着时色点的
# onTap 又是直接 return 的，点上去毫无反应。
# 1.9.126 把列表行与开关行的语义拆开之后，开关行是一个独立的
# android.widget.Switch 节点，desc 以「跟随壁纸取色」开头，`checked` 属性能
# 直接读出现状 —— 于是这一整步可以交给脚本。
function Get-NodeByDescPrefix {
  param([string]$Xml, [string]$Prefix)
  foreach ($m in [regex]::Matches($Xml, '<node[^>]*?>')) {
    $node = $m.Value
    $desc = [regex]::Match($node, 'content-desc="([^"]*)"').Groups[1].Value
    if ($desc -eq '') { continue }
    if (($desc -split '&#10;')[0].StartsWith($Prefix)) { return $node }
  }
  return $null
}

function Set-NeutralTheme {
  Tap-Desc '设置'
  Wait-Desc -Prefix '外观与列表' | Out-Null
  Tap-Desc '外观与列表'
  Wait-Desc -Prefix '跟随系统' | Out-Null

  $xml = Get-UiXml
  $node = Get-NodeByDescPrefix -Xml $xml -Prefix '跟随壁纸取色'
  if ($null -eq $node) {
    throw ('外观页没找到「跟随壁纸取色」这一行，当前屏幕：' + ((Get-DescList $xml) -join ' / '))
  }
  $checked = [regex]::Match($node, 'checked="(true|false)"').Groups[1].Value
  if ($checked -eq 'true') {
    $b = [regex]::Match($node, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    # 整行不响应手指（只有开关本体响应），所以点行尾那 70dp，不点行心。
    $tx = [int]$b.Groups[3].Value - 70
    $ty = [int](([int]$b.Groups[2].Value + [int]$b.Groups[4].Value) / 2)
    Invoke-Adb @('shell', 'input', 'tap', "$tx", "$ty") | Out-Null
    Start-Sleep -Milliseconds 1200
    $xml = Get-UiXml
    $node = Get-NodeByDescPrefix -Xml $xml -Prefix '跟随壁纸取色'
    $checked = [regex]::Match($node, 'checked="(true|false)"').Groups[1].Value
    if ($checked -ne 'false') { throw '点了行尾开关，动态取色还是开着的' }
  }

  # 动态取色关掉之后色点才响应（开着时 onTap 直接 return）。
  Tap-Desc '葱油橙'
  Start-Sleep -Milliseconds 800

  Back-To '外观与列表'
  Tap-Desc '菜谱'
  Wait-Desc -Prefix '我的食谱' | Out-Null
}

# 1.9.127：明暗也能自动切了。
#
# 以前浅色全靠手工在外观页点一下再跑，所以 1.9.119 之后每一轮都只有深色图
# （ledger §9.5 工具债第 4 条）。外观页「主题模式」是分段控件，三档
# 「跟随系统 / 浅色 / 深色」各自是一个可点节点，desc 就是档名本身——
# 不需要猜位置，也不用读 checked（分段控件的选中态没有 checked 属性，只能靠视觉）。
# 幂等：已经在这一档再点一次也只是重建一次，不改结果。
function Set-ThemeMode {
  param([ValidateSet('dark', 'light', 'system')] [string]$Mode)
  $label = @{ dark = '深色'; light = '浅色'; system = '跟随系统' }[$Mode]

  Tap-Desc '设置'
  # 1.9.127：设置页会保留上一次的滚动位置——上一轮 Stage 5 就是滚到底才点的「关于」，
  # 于是这轮进来时「外观与列表」已经滚出屏幕，dump 里找不到，Wait-Desc 卡满 8 秒抛错。
  # 分组第一行在任何滚动位置都得能等到，所以先往上滑两次回到顶部。
  for ($i = 0; $i -lt 2; $i++) {
    Invoke-Adb @('shell', 'input', 'swipe', '540', '900', '540', '1900', '300') | Out-Null
    Start-Sleep -Milliseconds 600
  }
  Wait-Desc -Prefix '外观与列表' | Out-Null
  Tap-Desc '外观与列表'
  Wait-Desc -Prefix '跟随系统' | Out-Null

  $xml = Get-UiXml
  if ($null -eq (Get-NodeByDescPrefix -Xml $xml -Prefix $label)) {
    throw ('外观页没找到「' + $label + '」，当前屏幕：' + ((Get-DescList $xml) -join ' / '))
  }
  Tap-Desc $label
  Start-Sleep -Milliseconds 1200

  # 切明暗会重建整棵树，滚动位置和页面栈都可能被重置，所以从设置页重新退回首页，
  # 不让后面的段接手一个"看起来在首页、其实在别处"的状态。
  Back-To '外观与列表'
  Tap-Desc '菜谱'
  Wait-Desc -Prefix '我的食谱' | Out-Null
  Write-Host ("  主题：已切到「" + $label + "」")
}

# 1.9.83：这台模拟器（swiftshader）连续拍八九页就会把整个 qemu 带崩——adb 从
# device offline 到进程直接消失都见过，重开一次就好。所以巡检拆成五段，每段单独
# 起 App、拍完就退；每段都不会撑到崩溃那个时长。-Stage 0 仍是"一口气全拍"。
#   1 = 00–08（设置九页）  2 = 10 详情、10b 烹饪、10c 烹饪食材面板、11 编辑
#   3 = 12 选菜、12b 弹层、13 清单、14 统计
#   4 = 15 裁切、16 检查配图  5 = 09 关于（单独一段，拍完不返回）
# 段与段之间不重启 App：App 已经在跑就只切到首页，强停再拉起是这台模拟器最容易崩的一下。
Write-Host "输出目录：$OutDir  阶段：$Stage"

$CapOf = @{
  '00-首页' = '首页'
  '01-设置' = '设置'
  '02-外观与列表' = '外观与列表'
  '03-烹饪模式' = '烹饪模式'
  '04-底部导航栏' = '底部导航栏'
  '05-数据与备份' = '数据与备份'
  '06-封面体检' = '封面体检'
  '07-识别' = '识别'
  '08-识别规则' = '识别规则'
  '09-关于' = '关于'
  '10-详情' = '详情（第一张有封面的菜）'
  '10b-烹饪步骤' = '烹饪步骤（全屏一张纸）'
  '10c-烹饪食材面板' = '烹饪食材面板（看食材）'
  '11-编辑菜谱' = '编辑菜谱'
  '12-选菜' = '选菜'
  '12b-今天吃什么' = '今天吃什么（弹层）'
  '13-采购清单' = '采购清单'
  '14-统计' = '统计'
  '15-裁切页' = '裁切页（框封面）'
  '16-检查配图' = '检查配图（识别后）'
}

$shots = [System.Collections.Generic.List[object]]::new()
function Add-Shot {
  param([string]$Name, [string]$Cap)
  $p = Shot $Name
  $shots.Add([pscustomobject]@{ Name = $Name; Path = $p; Cap = $Cap })
  Write-Host ("  拍好 " + $Name)
}

# 抽屉贴底检查（1.9.127 A8 第十一批加）。
#
# 起因：烹饪「看食材」抽屉在 135% 下把最后两行排到屏外，拍出来的 10c 只是
# "看着只有那么多"，两轮巡检差分 0.000%，谁也没发现（§33、§34）。
# 根因是 M3E 抽屉只定顶边、不收紧内容高度，内容自己不报高度就整块溢出。
#
# 判据：抽屉打开时，把手节点之下**所有**desc 节点的最大 bottom。落到屏底
# 60px 以内就当"贴着屏底"，记一条告警（不中断巡检——一页裁切不该让整轮白跑）。
# 不是抽屉态（页面上没有「拖动把手」）就跳过并说一声。
function Assert-SheetNotClipped {
  param([string]$Name, [int]$Margin = 60)
  $xml = Get-UiXml
  $nodes = @()
  foreach ($m in [regex]::Matches($xml, '<node[^>]*/?>')) {
    $desc = [regex]::Match($m.Value, 'content-desc="([^"]*)"').Groups[1].Value
    $b = [regex]::Match($m.Value, 'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')
    if (-not $b.Success) { continue }
    $nodes += [pscustomobject]@{
      Desc   = $desc
      Left   = [int]$b.Groups[1].Value
      Top    = [int]$b.Groups[2].Value
      Right  = [int]$b.Groups[3].Value
      Bottom = [int]$b.Groups[4].Value
    }
  }
  $handle = $nodes | Where-Object { $_.Desc -like '*拖动把手*' } | Select-Object -First 1
  if (-not $handle) {
    Write-Host ("  抽屉 " + $Name + "：当前不是抽屉态，跳过贴底检查")
    return
  }
  # 屏幕高从全屏遮罩节点（0,0 起、desc 非空、最靠下那个）反推，不写死 2400。
  $full = $nodes | Where-Object { $_.Left -eq 0 -and $_.Top -eq 0 -and $_.Desc -ne '' } |
    Sort-Object Bottom -Descending | Select-Object -First 1
  $screenH = if ($full) { $full.Bottom } else { 2400 }
  $content = $nodes | Where-Object {
    $_.Desc -ne '' -and $_.Top -ge $handle.Top -and $_.Desc -notlike '*拖动把手*'
  }
  if (-not @($content).Count) {
    Write-Host ("  抽屉 " + $Name + "：把手下面没有内容节点，跳过")
    return
  }
  $last = $content | Sort-Object Bottom -Descending | Select-Object -First 1
  $label = ($last.Desc -split '&#10;')[0]
  if ($last.Bottom -ge ($screenH - $Margin)) {
    $script:clipWarns.Add($Name + "：末项「" + $label + "」底 " + $last.Bottom + " / 屏高 " + $screenH)
    Write-Host ("  [裁切告警] " + $Name + " 末项「" + $label + "」底 " + $last.Bottom + " / " + $screenH)
  } else {
    Write-Host ("  抽屉 " + $Name + "：末项「" + $label + "」底 " + $last.Bottom +
      "，离屏底 " + ($screenH - $last.Bottom) + "px")
  }
}

$script:clipWarns = [System.Collections.Generic.List[string]]::new()
$script:skippedSheets = [System.Collections.Generic.List[string]]::new()
$script:emulatorRestarts = 0
$script:emuRestarted = $false

# 打开一个抽屉、量一眼、关掉。1.9.127 A8 第十一批：这五处（长按菜单 / 标签筛选 /
# 附近设备 / 封面操作 / 单位弹层）是"顺路体检"，不是要拍的页面本身——
# 任何一步失败只打印并记账，不让整段巡检挂掉；但也不会静默，收尾会列出"没测到"。
function Assert-SheetBy {
  param(
    [string]$Name,
    [scriptblock]$Open,
    [string]$BackTo,
    [int]$Margin = 60
  )
  $opened = $false
  try {
    & $Open
    Wait-Desc -Prefix '关闭' -TimeoutSeconds 8 | Out-Null
    $opened = $true
    Assert-SheetNotClipped -Name $Name -Margin $Margin
  } catch {
    Write-Host ("  抽屉 " + $Name + " 没打开，跳过：" + $_.Exception.Message.Split("`n")[0])
    $script:skippedSheets.Add($Name)
    # 点了但没弹层时页面可能留了个菜单（比如详情页的「更多」），有就撤掉，别带进下一页。
    if (@(Find-DescPoints -Xml (Get-UiXml) -Prefix '拖动把手').Count -gt 0) {
      Invoke-Adb @('shell', 'input', 'keyevent', '4') | Out-Null
      Start-Sleep -Milliseconds 900
    }
    return
  }
  if ($opened) {
    Invoke-Adb @('shell', 'input', 'keyevent', '4') | Out-Null
    Start-Sleep -Milliseconds 900
    if ($BackTo -ne '') {
      try {
        Wait-Desc -Prefix $BackTo -TimeoutSeconds 6 | Out-Null
      } catch {
        Write-Host ("  关掉 " + $Name + " 之后没回到「" + $BackTo + "」，后面可能对不上")
      }
    }
  }
}

# 每一段都从"App 首页"开始。1.9.83：App 已经在跑就不再 force-stop + 重启
# ——这台模拟器上"强停再拉起"是最容易把 qemu 带走的一下，而分段跑本来就不需要
# 重启进程，回到首页即可。
function Start-App {
  # 1.9.83 的教训：**不要 force-stop 这个 App**。这台模拟器上"强停 + 重新拉起"
  # 几乎每次都把 qemu 整个带走（adb 直接 offline，进程消失）。分段跑本来也不需要
  # 重启进程，只要保证起点在首页。
  $running = ((& $Adb shell pidof $Package 2>$null) -join '').Trim()
  if ($running -eq '') {
    Invoke-Adb @('shell', 'monkey', '-p', $Package, '-c', 'android.intent.category.LAUNCHER', '1') | Out-Null
    Start-Sleep -Seconds 6
  }
  # 底栏的「菜谱」只在这一层有：上一段可能停在某个子页（识别规则 / 编辑），
  # 返回箭头才是唯一出口。最多退三次，退到首页就停（多按一次会把 App 退到桌面）。
  #
  # 1.9.126：编辑页有未保存的改动时，按一次返回先弹「还没保存 / 继续编辑 / 放弃」，
  # 不答它就一直停在那儿——Stage 4 收尾停在编辑页，Stage 5 开头就卡死过一次。
  # 所以每退一步先看一眼是不是在问话，问就把「放弃」点掉，再继续退。
  #
  # 1.9.127：**退过头是个死循环**。一旦前一环已经把 App 退到桌面，dump 里永远没有
  # 「菜谱」，这个循环会一路按回退到系统里最底下的那个应用（这轮退进了 Google 搜索，
  # 后面每个 Wait-Desc 都报"没见到"）。所以每轮先看前台包名：**不是本 App 就直接拉起，
  # 不再按返回**。拉起用 am start，不用 force-stop（1.9.83：强停会把 qemu 带走）。
  for ($i = 0; $i -lt 4; $i++) {
    $focus = (& $Adb shell dumpsys window 2>$null | Select-String 'mCurrentFocus') -join ''
    if ($focus -notmatch [regex]::Escape($Package)) {
      Write-Host '  前台不是本 App（退过头了），直接拉起'
      Invoke-Adb @('shell', 'am', 'start', '-n', "$Package/com.yg.recipe_book.MainActivity") | Out-Null
      Start-Sleep -Seconds 3
      continue
    }
    $xml = Get-UiXml
    if ($xml -match 'content-desc="菜谱"') { break }
    if (((Get-DescList $xml) -join ' ') -match '还没保存|继续编辑') {
      Tap-DescLike '放弃'
      Start-Sleep -Milliseconds 800
      continue
    }
    Invoke-Adb @('shell', 'input', 'keyevent', '4') | Out-Null
    Start-Sleep -Milliseconds 900
  }
  Tap-Desc '菜谱'
  Wait-Desc -Prefix '我的食谱' | Out-Null
}

$runAll = ($Stage -eq 0)

if ($Theme -ne 'dark' -and -not ($runAll -or $Stage -eq 1)) {
  Write-Warning ("-Theme " + $Theme + " 只在 Stage 0 / 1 生效；Stage " + $Stage + " 是直接跳子页的，主题保持当前状态")
}

# ---------- 第 1 段：设置九页 ----------
if ($runAll -or $Stage -eq 1) {
  Invoke-Stage -Name '第 1 段（设置九页）' -Body {
  Start-App
  if ($Seed) { Set-NeutralTheme }
  # 1.9.127：明暗一律显式切。'dark' 以前只表示"不切、保持现状"，于是上一次跑完
  # 留在浅色时，这一轮会把浅色图当深色图拍下来——深色那条链一直是靠人工确认的。
  # Set-ThemeMode 幂等（点已经是选中的那一档也没事），两档都走同一条路。
  Set-ThemeMode $Theme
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
  # 1.9.127：这颗按钮按状态换文案（默认顺序 / 改过顺序两种），等一个固定的词会卡住。
  Wait-AnyDesc @('已经是默认顺序', '恢复默认顺序') | Out-Null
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
  }
}

# ---------- 第 2 段：详情、编辑 ----------
# 详情页必须进**有封面**的那道菜：封面上那四层（进光、暗角、顶部压暗、底部渐隐）
# 只有有图才拍得到；有没有封面在详情页是两种页头，不是进哪张都一样（1.9.83）。
# 1.9.126 之前固定点「葱油拌面」，菜不在列表里就整段失败，改成按 dump 挑第一张
# 有封面的卡（见 Tap-FirstCoveredCard）。
if ($runAll -or $Stage -eq 2) {
  Invoke-Stage -Name '第 2 段（详情、烹饪、编辑）' -Body {
  Start-App

  Tap-FirstCoveredCard
  Wait-Desc -Prefix '返回' | Out-Null
  Add-Shot '10-详情' '详情（第一张有封面的菜）'

  # 附近设备分享（lan_share_sheet）：详情页右上「更多」→ 菜单第一项。
  # 这份文案是全站最长的（五条排查建议），最容易在 135% 下把按钮挤到屏外。
  Assert-SheetBy -Name 'lan-share' -BackTo '返回' -Margin $ClipMargin -Open {
    Tap-Desc '更多'
    Start-Sleep -Milliseconds 700
    Tap-Desc '发给附近设备'
  }

  # 1.9.92：烹饪模式以前没进过巡检。它是全屏一张纸——没有标题栏、正文 28 号起、
  # 底下两颗胶囊，跟其他页不是同一套写法，135% 下最容易出事的就是这一步正文。
  # 从详情页底栏进去（「开始烹饪」），拍完用左上角的叉退回来，再继续拍编辑页。
  Tap-Desc '开始烹饪'
  Wait-Desc -Prefix '退出烹饪' | Out-Null
  Add-Shot '10b-烹饪步骤' '烹饪步骤（全屏一张纸）'

  # 1.9.127 A8 之后补的一页：烹饪模式的**食材面板**。
  #
  # 起因是 A8 乙（用料行字号 14 → 15）在两轮巡检里都是 0.000%——食材面板要点
  # 右上角那颗「看食材」才拉起，10b 拍的是步骤正文首屏，改动根本不在画面里。
  # 连续两次靠手工 adb 补拍，说明这是巡检的盲区，不是偶然。
  #
  # 面板节点的整页 desc 形如「关闭\n食材\n2 人份」，第一行是「关闭」，
  # 所以用 `关闭` 前缀等它起来。没有食材的菜不会给「看食材」按钮，
  # 这时跳过并说一声，不让 Stage 2 整段失败。
  $cookXml = Get-UiXml
  if ((Find-DescPoints -Xml $cookXml -Prefix '看食材').Count -gt 0) {
    Tap-Desc '看食材'
    Wait-Desc -Prefix '关闭' | Out-Null
    Add-Shot '10c-烹饪食材面板' '烹饪食材面板（右上「看食材」）'
    # 拍完先量一眼末行位置：这一页存在的意义就是盯抽屉高度，不能只看图（§34）。
    Assert-SheetNotClipped -Name '10c-烹饪食材面板' -Margin $ClipMargin
    # 关面板：按一次返回撤掉弹层；万一没撤掉（比如焦点不在弹层上）再按一次，
    # 但**绝不能按第三次**——这一下会把 App 退回桌面（1.9.127 实测）。
    Invoke-Adb @('shell', 'input', 'keyevent', '4') | Out-Null
    Start-Sleep -Milliseconds 900
    try {
      Wait-Desc -Prefix '退出烹饪' -TimeoutSeconds 4 | Out-Null
    } catch {
      Write-Host '  面板没关掉，再按一次返回'
      Invoke-Adb @('shell', 'input', 'keyevent', '4') | Out-Null
      Start-Sleep -Milliseconds 900
      Wait-Desc -Prefix '退出烹饪' | Out-Null
    }
  } else {
    Write-Host '  这道菜没有食材，跳过 10c-烹饪食材面板'
  }

  Tap-Desc '退出烹饪'
  Wait-Desc -Prefix '返回' | Out-Null

  Tap-Desc '编辑'
  Wait-Desc -Prefix '编辑菜谱' | Out-Null
  Add-Shot '11-编辑菜谱' '编辑菜谱'

  # 封面操作（cover_actions）：编辑页点封面块。文案随有无图变，两种都认。
  Assert-SheetBy -Name 'cover-actions' -BackTo '编辑菜谱' -Margin $ClipMargin -Open {
    $cx = Get-UiXml
    if (@(Find-DescPoints -Xml $cx -Prefix '换一张成品图').Count -gt 0) {
      Tap-Desc '换一张成品图'
    } elseif (@(Find-DescPoints -Xml $cx -Prefix '补一张封面').Count -gt 0) {
      Tap-Desc '补一张封面'
    } else {
      throw '编辑页没找到封面块'
    }
  }

  # 单位/分组这类输入弹层（_askChoice，带 viewInsets 的 SingleChildScrollView）：
  # 滚到用料区点「用料分组：主料」。chip 一屏放不下时这条最容易顶到屏底。
  Assert-SheetBy -Name 'choice-sheet' -BackTo '编辑菜谱' -Margin $ClipMargin -Open {
    $hit = $false
    for ($i = 0; $i -lt 4; $i++) {
      if (@(Find-DescPoints -Xml (Get-UiXml) -Prefix '用料分组').Count -gt 0) { $hit = $true; break }
      Invoke-Adb @('shell', 'input', 'swipe', '540', '1900', '540', '1150', '350') | Out-Null
      Start-Sleep -Milliseconds 800
    }
    if (-not $hit) { throw '滚了四次也没看到「用料分组」' }
    Tap-Desc '用料分组'
  }
  }
}

# ---------- 第 3 段：选菜、弹层、清单、统计 ----------
if ($runAll -or $Stage -eq 3) {
  Invoke-Stage -Name '第 3 段（选菜、清单、统计）' -Body {
  Start-App

  # 首页的两处抽屉：卡片长按菜单（card_actions）、按标签筛选（0.45 屏上限）。
  # 都只在首页存在，赶在跳去选菜之前做掉；做完都要停在首页。
  Assert-SheetBy -Name 'card-actions' -BackTo '按标签筛选' -Margin $ClipMargin -Open {
    $pt = Get-FirstCardPoint
    Invoke-Adb @('shell', 'input', 'swipe', "$($pt.X)", "$($pt.Y)", "$($pt.X)", "$($pt.Y)", '800') | Out-Null
    Start-Sleep -Milliseconds 500
  }
  Assert-SheetBy -Name 'tag-sheet' -BackTo '按标签筛选' -Margin $ClipMargin -Open {
    Tap-Desc '按标签筛选'
  }

  Tap-Desc '选菜'
  Wait-Desc -Prefix '今天吃什么' | Out-Null
  Add-Shot '12-选菜' '选菜'

  # 1.9.73 起把「今天吃什么」弹层也拍进来：底部弹层的字号和间距跟页面不是同一套
  # 写法（说明句曾是 12 号），最容易漏。
  Tap-Desc '今天吃什么'
  Wait-Desc -Prefix '就这些' | Out-Null
  Add-Shot '12b-今天吃什么' '今天吃什么（弹层）'
  Assert-SheetNotClipped -Name '12b-今天吃什么' -Margin $ClipMargin
  # 只按一次返回：弹层盖在最上面，这一下撤掉的是弹层自己（连按两次会退到桌面）。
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
  }
}

# ---------- 第 4 段：裁切页 / 检查配图（1.9.82 起）----------
# 这两页要过系统选图（photopicker）。它的格子只给「Photo taken on …」这种 desc，
# 布局也依机型而变，所以整块 try 包住：任何一步对不上就打印原因、重开 App 接着往下走，
# 不让巡检因为"图库对不上"整条挂掉。夹具见 tool/fixtures/README.md。
if (($runAll -or $Stage -eq 4) -and -not $SkipCropPages) {
  Invoke-Stage -Name '第 4 段（裁切页、检查配图）' -Body {
  Start-App
  try {
    Push-Fixtures
    Tap-Desc '菜谱'
    Wait-Desc -Prefix '我的食谱' | Out-Null
    Tap-DescLike '番茄牛腩汤'
    # 1.9.96：这条链原来假设"点一下卡片就进编辑页"。实测它会看落点——点在卡片主体上
    # 进的是详情页（元素里有「编辑 / 删除 / 开始烹饪」），这时得先点一下「编辑」
    # 才到带「补一张封面」的编辑页。先探一下，不对就补一刀，别整段跳过去。
    if (-not (Test-Desc -Prefix '补一张封面' -TimeoutSeconds 4)) {
      if (Test-Desc -Prefix '编辑' -TimeoutSeconds 3) {
        Tap-Desc '编辑'
      }
    }
    Wait-Desc -Prefix '补一张封面' | Out-Null
    Tap-Desc '补一张封面'
    Wait-Desc -Prefix '从相册' | Out-Null
    Tap-Desc '从相册'
    Wait-Desc -Prefix 'Photo taken' | Out-Null
    # 第二张是 16:9 的封面源图（竖版菜谱图后推、排在前面）
    Tap-PhotoTile -Xml (Get-UiXml) -Index 1
    Wait-Desc -Prefix '封面图' | Out-Null
    Add-Shot '15-裁切页' '裁切页（框封面）'
    Tap-Desc '不要这张'
    Wait-Desc -Prefix '补一张封面' | Out-Null
  } catch {
    Write-Host ("  跳过裁切页：" + $_.Exception.Message)
    Reset-App
  }

  try {
    Tap-DescLike '番茄牛腩汤'
    Wait-Desc -Prefix '返回' | Out-Null
    Tap-Desc '编辑'
    Wait-Desc -Prefix '编辑菜谱' | Out-Null
    # 编辑页右上那枚「从图片识别菜谱」直接拉系统选图，中间没有「拍一张 / 从相册」那层。
    #
    # 1.9.127：原来写死 index 0，理由是"第一张是竖版菜谱图"。
    # 实测图库顺序会变，而且同一轮里混着各种截图：12/11 这轮是
    # 0=编辑页截图、1=关于页截图、2=菜谱详情页、3=纯色封面测试图。
    # 只有 2 号有「用料 / 第 1 步」，写死 0 或"试前两张"都拍不到，整页就缺。
    # 现在把选图页的图片数出来，逐张试，哪张认出来就停；全试完都不认才报错。
    $gotReview = $false
    $idx = 0
    while ($true) {
      if (-not (Test-Desc -Prefix '从图片识别菜谱' -TimeoutSeconds 3)) {
        # 上一张选完没回到编辑页（还停在选图或识别中）：先退一步再试
        Tap-Desc '返回'
        Start-Sleep -Milliseconds 800
      }
      Tap-Desc '从图片识别菜谱'
      Wait-Desc -Prefix 'Photo taken' | Out-Null
      $px = Get-UiXml
      $n = 0
      foreach ($m in [regex]::Matches($px, '<node[^>]*/?>')) {
        if ([regex]::Match($m.Value, 'content-desc="([^"]*)"').Groups[1].Value.StartsWith('Photo taken')) { $n++ }
      }
      if ($idx -ge $n) {
        Write-Host ("  图库共 $n 张，都试过了")
        Tap-Desc '返回'
        Start-Sleep -Milliseconds 800
        break
      }
      Tap-PhotoTile -Xml $px -Index $idx
      # 选完图本地 OCR 约 10 秒，两种落点：
      #   认出来了 → 「检查配图」（封面 + 三步框选）
      #   只认到字   → 一层「识别到的原始文字 / 复制全部 / 关闭」的预览，得点「关闭」才回编辑页
      # 原来只知道等「检查配图」，预览层一弹就再也等不到，后面的点击全落在预览层上，
      # 于是第一张失败之后一路错位。这里两个分支都接。
      $deadline = (Get-Date).AddSeconds(25)
      while ((Get-Date) -lt $deadline) {
        $cx = Get-UiXml
        $ds = (@(Get-DescList $cx) -join ' ')
        if ($ds -match '检查配图') { $gotReview = $true; break }
        if ($ds -match '识别到的原始文字') {
          Write-Host ("  第 " + ($idx + 1) + "/" + $n + " 张只认到原文，关掉换下一张")
          Tap-DescLike '关闭'
          Start-Sleep -Milliseconds 800
          break
        }
        Start-Sleep -Milliseconds 400
      }
      if ($gotReview) { break }
      if (-not ($ds -match '识别到的原始文字')) {
        Write-Host ("  第 " + ($idx + 1) + "/" + $n + " 张没认出菜谱，换下一张")
      }
      $idx++
    }
    if (-not $gotReview) { throw '图库里没有认得出「用料 / 第 1 步」的图，复核页没弹出来' }
    Add-Shot '16-检查配图' '检查配图（识别后）'
    Tap-Desc '完成'
    Wait-Desc -Prefix '编辑菜谱' | Out-Null
    # 识别会改编辑页里的字段，这里只丢弃、不保存：返回会问一句
    # （1.9.126：问话是「还没保存 / 继续编辑 / 放弃」，原来按「丢弃」找，永远点不到）
    Tap-Desc '返回'
    Start-Sleep -Milliseconds 900
    $xml = Get-UiXml
    if (((Get-DescList $xml) -join ' ') -match '还没保存|继续编辑') {
      Tap-DescLike '放弃'
    }
    Start-Sleep -Milliseconds 600
  } catch {
    Write-Host ("  跳过检查配图：" + $_.Exception.Message)
    Reset-App
  }
  }
}

# ---------- 第 5 段：关于（单独一段，拍完不返回）----------
# 这一页必须单独跑：1.9.83 的模拟器在"从关于按返回"这一下必崩（连试 5 次，
# 五次都断在同一个动作上）。它没有后续依赖，拍完就结束，所以放在最后一段。
if ($runAll -or $Stage -eq 5) {
  Invoke-Stage -Name '第 5 段（关于）' -Body {
  Start-App
  Tap-Desc '设置'
  Wait-Desc -Prefix '外观与列表' | Out-Null

  # 「关于」在最后一组，135% 下这一行会掉到屏外。
  # 1.9.96 实测：按"bounds 落在 250..2100 就算看见了"判断会骗自己——Flutter 给屏外
  # 节点也编了坐标（`[53,1987][1028,2022]`），第 1 轮就判定"已看见"、一次都不滚，
  # 结果点在底栏下方的空白里，页面纹丝不动。设置页总共就两屏多一点，直接滚到底最省事。
  for ($i = 0; $i -lt 2; $i++) {
    Invoke-Adb @('shell', 'input', 'swipe', '540', '1700', '540', '700', '350') | Out-Null
    Start-Sleep -Milliseconds 700
  }
  # 惯性还没停就 dump，拿到的 bounds 和真正落点差一截（1.9.92 实测点空两次）。
  # 惯性还没停就 dump，拿到的 bounds 和真正落点差一截（1.9.92 实测点空两次）。
  # 1.9.96：改成"连续两次 dump 的「关于」bounds 一模一样"才算停稳，比固定等 800ms 可靠。
  Wait-DescStable -Needle '关于'

  # 点完必须真的进了关于页：候选点空是这条链上唯一的失败点，交回给人补拍就等于没修。
  # 1.9.96 实测又补一刀：滚到底时行容器节点会散掉，只剩行内那行文字（中心贴着底栏，
  # 点不动）。这时往回滚一小段让整行完整进屏，容器才会重新出现——所以点空一次就
  # 回滚重来，而不是直接抛错。
  $entered = $false
  for ($try = 1; $try -le 3; $try++) {
    try {
      Tap-DescUntil -Needle '关于' -Expect '获取更新' -WaitSeconds 15 -Rounds 1
      $entered = $true
      break
    } catch {
      Write-Host ("  第 $try 次没点进去，回滚 280 再来：" + $_.Exception.Message.Split("`n")[0])
      Invoke-Adb @('shell', 'input', 'swipe', '540', '1300', '540', '1580', '280') | Out-Null
      Wait-DescStable -Needle '关于'
    }
  }
  if (-not $entered) { throw '关于页点了三次都没进去' }
  Add-Shot '09-关于' '关于'
  }
}

# ---------- 拼总览 ----------

# 分段跑时每段只拍自己那几页，所以拼总览一律以目录里的文件为准：文件名排序，
# 说明文字从上面的 $CapOf 取。$CapOf 里每一页都在目录里才拼，缺哪页就不拼（并说出来）。
$present = @(Get-ChildItem -LiteralPath $OutDir -Filter '*.png' |
  Where-Object { $_.Name -ne '总览.png' } | Sort-Object Name)
$missing = @($CapOf.Keys | Where-Object { -not ($present.Name -contains ($_ + '.png')) })
if ($missing.Count -gt 0) {
  Write-Host ('  还缺 ' + $missing.Count + ' 页：' + (($missing | Sort-Object) -join '、'))
  Write-Host '  补齐后再跑一次这一段就会拼总览。'
  # 分段跑也要把贴底告警说出来：它跟"总览拼不拼"是两回事。
  if ($script:clipWarns.Count -gt 0) {
    Write-Host ''
    Write-Host ('抽屉贴底告警 ' + $script:clipWarns.Count + ' 条：')
    foreach ($w in $script:clipWarns) { Write-Host ('  · ' + $w) }
  }
  if ($script:skippedSheets.Count -gt 0) {
    Write-Host ('抽屉没测到：' + ($script:skippedSheets -join '、'))
  }
  if ($script:emulatorRestarts -gt 0) {
    Write-Host ('模拟器自动重启 ' + $script:emulatorRestarts + ' 次。')
  }
  return
}

$shots = @()
foreach ($f in $present) {
  $n = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
  $shots += [pscustomobject]@{ Name = $n; Path = $f.FullName; Cap = $CapOf[$n] }
}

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
if ($script:clipWarns.Count -gt 0) {
  Write-Host ''
  Write-Host ('抽屉贴底告警 ' + $script:clipWarns.Count + ' 条（末项落进屏底 60px 内，图上看着"只有那么多"就是裁切）：')
  foreach ($w in $script:clipWarns) { Write-Host ('  · ' + $w) }
} else {
  Write-Host '抽屉贴底检查：拍到的抽屉末项都离屏底 60px 以上。'
}
if ($script:skippedSheets.Count -gt 0) {
  $skipLine = '抽屉没测到 ' + $script:skippedSheets.Count + ' 处（路径没走通，不代表它没问题）：' + ($script:skippedSheets -join '、')
  Write-Host $skipLine
} else {
  Write-Host '抽屉覆盖：7 处全测到（10c、12b、卡片长按、标签筛选、附近设备、封面操作、单位弹层）。'
}
if ($script:emulatorRestarts -gt 0) {
  Write-Host ('模拟器自动重启 ' + $script:emulatorRestarts + ' 次（掉线后自己爬起来，段已重跑）。')
}


