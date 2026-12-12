param([Parameter(Mandatory=$true)] [string]$Exe, [string]$Stage, [string]$EvidenceDir)
$ErrorActionPreference = 'Stop'
$tools = Join-Path $PSScriptRoot '../../usegoodai-codex-installer/quick-connect/tools'
. "$tools/windows_desktop_ready.ps1" -Evidence $EvidenceDir -Library
$target = (Resolve-Path -LiteralPath $Exe).Path
$until = (Get-Date).AddSeconds(55)
$names = @()
$hint = ''
try {
  do {
    Start-Sleep -Milliseconds 450
    $window = Get-Process -ErrorAction SilentlyContinue | Where-Object {
      $_.Path -ieq $target -and $_.MainWindowHandle -ne [IntPtr]::Zero
    } | Select-Object -First 1
    if (!$window) {continue}
    $h = $window.MainWindowHandle
    $tree = [System.Windows.Automation.AutomationElement]::FromHandle($h)
    $nodes = @($tree.FindAll($desc,$all) | Where-Object {!$_.Current.IsOffscreen})
    $names = @($nodes | ForEach-Object {([string]$_.Current.Name).Trim()})
    $button = $null
    if ($Stage -eq 'start') {
      $button = $nodes | Where-Object {$_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -and ([string]$_.Current.Name).Trim() -ceq '接入'} | Select-Object -First 1
      if (!$button -or !$button.Current.IsEnabled) {continue}
      $checks = @($nodes | Where-Object {$_.Current.ControlType -eq [System.Windows.Automation.ControlType]::CheckBox})
      $chosen = @($checks | Where-Object {$_.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState -eq 'On'})
      $picked = @($chosen | ForEach-Object { ([string]$_.Current.Name).Trim() })
      if ($chosen.Count -ne 2 -or $picked -cnotcontains 'Codex' -or $picked -cnotcontains '生图工具') { $hint = "Expected 2 selected, found $($chosen.Count)"; continue }
    } elseif ($Stage -eq 'legacy') {
      if (!($names -match '还缺.*Codex.*生图工具') -or !($names -contains '复制链接')) {continue}
    } elseif ($Stage -in @('partial','duplicate')) {
      if (!($names -match '已导入\s*1\s*项.*1\s*项未完成') -or !($names -match '还缺生图工具') -or ($names -match '导入成功')) {continue}
    } elseif ($Stage -eq 'offline') {
      if (!($names -match '导入成功') -or !($names -contains '完成') -or @($names -match '网络(异常|超时)，未查到余额').Count -ne 2) {continue}
    } elseif ($Stage -in @('finish','reconnect')) {
      if (!($names -match '导入成功') -or !($names -contains '完成') -or !($names -match '余额不足') -or !($names -match 'IP')) {continue}
    } else {throw "Unknown stage $Stage"}
    # A first WSL dialog can interrupt window switching after opening the site.
    # Re-evaluate focus after each transient, never accept hidden controls.
    $returnToPicker = {
      if ((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -eq $h) {return}
      Select-HelperTaskbar $h $Stage
      $front = Describe ([DesktopReadyNative]::GetForegroundWindow())
      if ($front.name -in @('msedge','chrome') -and $front.hwnd -ne $h.ToInt64()) {
        Capture "$Stage-browser"
        [DesktopReadyNative]::NextWindow()
        Start-Sleep -Milliseconds 800
      }
    }
    Assert-VisibleTarget $h $Stage $returnToPicker
    $visible = @($nodes | Where-Object { ([string]$_.Current.Name).Trim() -match '^(接入|完成|复制链接|.*导入成功|已导入\s*1\s*项)' })
    if (!$visible.Count) { throw 'Expected visible picker controls' }
    foreach ($node in $visible) {
      $r=$node.Current.BoundingRectangle
      $x=[int]($r.X+$r.Width/2); $y=[int]($r.Y+$r.Height/2)
      $hit=Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y))))
      if ($hit -ne $h -or (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h) {throw "Obstructed picker control at $Stage"}
    }
    if ($Stage -eq 'reconnect') {
      foreach ($item in 'Codex','生图工具') {
        $box = @($nodes | Where-Object {$_.Current.ControlType -eq [System.Windows.Automation.ControlType]::CheckBox -and $_.Current.Name -ceq $item})
        if ($box.Count -ne 1) {throw "Expected one checkbox for $item"}
        $toggle = $box[0].GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
        if ($toggle.Current.ToggleState -ne 'Off') {throw "$item unexpectedly remained selected"}
        Click-Visible $box[0] $h
        if ($toggle.Current.ToggleState -ne 'On') {throw "Failed to select $item"}
      }
      $button = $nodes | Where-Object {$_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -and ([string]$_.Current.Name).Trim() -ceq '接入'} | Select-Object -First 1
      if (!$button) {throw 'Could not reselect and submit after going offline'}
    }
    Capture $Stage
    $names | Set-Content -Encoding UTF8 (Join-Path $EvidenceDir "$Stage-controls.txt")
    if ($button) {Click-Visible $button $h}
    Write-Host "PASS visible picker $Stage"
    exit 0
  } while ((Get-Date) -lt $until)
  throw "Picker did not reach $Stage $hint"
} catch {
  $names | Set-Content -Encoding UTF8 (Join-Path $EvidenceDir "$Stage-failed-controls.txt")
  Capture "$Stage-failed"
  throw
}
