param([Parameter(Mandatory=$true)] [string]$Exe, [string]$Stage, [string]$EvidenceDir)
$ErrorActionPreference = 'Stop'
$tools = Join-Path $PSScriptRoot '../../usegoodai-codex-installer/quick-connect/tools'
. "$tools/windows_desktop_ready.ps1" -Evidence $EvidenceDir -Library
if ($Stage -eq 'diagnostic') {
  $null = Snapshot 'failure-desktop'
  exit 0
}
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
    if ($Stage -in @('start','image-only')) {
      $button = $nodes | Where-Object {$_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -and ([string]$_.Current.Name).Trim() -ceq '接入'} | Select-Object -First 1
      if (!$button -or !$button.Current.IsEnabled) {continue}
      $checks = @($nodes | Where-Object {$_.Current.ControlType -eq [System.Windows.Automation.ControlType]::CheckBox})
      $chosen = @($checks | Where-Object {$_.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern).Current.ToggleState -eq 'On'})
      $picked = @($chosen | ForEach-Object { ([string]$_.Current.Name).Trim() })
      if ($Stage -eq 'start') {
        if ($chosen.Count -ne 2 -or $picked -cnotcontains 'Codex' -or $picked -cnotcontains '生图工具') { $hint = "Expected 2 selected, found $($chosen.Count)"; continue }
      } elseif ($chosen.Count -ne 1 -or $picked -cnotcontains '生图工具' -or $names -notcontains 'Codex') {
        $hint = 'Only image should be selected'; continue
      }
    } elseif ($Stage -eq 'reopen') {
      $button = $nodes | Where-Object {$_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -and $_.Current.Name -ceq '一键接入'} | Select-Object -First 1
      if (!$button -or !$button.Current.IsEnabled -or $names -contains '选择接入项目') {continue}
    } elseif ($Stage -eq 'missing') {
      if (!($names -match '网络异常，无法获取或创建密钥') -or ($names -match '导入成功') -or !($names -contains '重试')) {continue}
      $button = $nodes | Where-Object {$_.Current.Name -ceq '填写生图工具密钥'} | Select-Object -First 1
      if (!$button) {continue}
    } elseif ($Stage -eq 'paste') {
      $field = $nodes | Where-Object {$_.Current.Name -ceq '粘贴生图工具密钥' -and $_.Current.IsPassword} | Select-Object -First 1
      if (!$field -or !$field.Current.HasKeyboardFocus) {continue}
      $button = $nodes | Where-Object {$_.Current.Name -ceq '重试'} | Select-Object -First 1
      if (!$button -or !$button.Current.IsEnabled) {continue}
    } elseif ($Stage -eq 'recovered') {
      if (!($names -match '导入成功') -or !($names -contains '完成') -or @($names -match '网络(异常|超时)，未查到余额').Count -ne 1) {continue}
    } elseif ($Stage -eq 'legacy') {
      if (!($names -match '还缺.*Codex.*生图工具') -or !($names -contains '复制链接')) {continue}
    } elseif ($Stage -in @('partial','duplicate')) {
      if (!($names -match '已导入\s*1\s*项.*1\s*项未完成') -or !($names -match '还缺生图工具') -or ($names -match '导入成功')) {continue}
    } elseif ($Stage -eq 'offline') {
      if (!($names -match '导入成功') -or !($names -contains '完成') -or @($names -match '网络(异常|超时)，未查到余额').Count -ne 2) {continue}
      $button = $nodes | Where-Object {$_.Current.Name -ceq '完成'} | Select-Object -First 1
      if (!$button) {continue}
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
    $visible = @($nodes | Where-Object { ([string]$_.Current.Name).Trim() -match '^(接入|完成|一键接入|重试|复制链接|.*导入成功|已导入\s*1\s*项)' })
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
    if ($Stage -eq 'paste') {
      # DOM focus after opening the field does not guarantee native keyboard
      # focus. Click inside the visible field before pasting.
      Click-Visible $field $h
      if (!$field.Current.HasKeyboardFocus -or !$field.Current.IsPassword) {throw 'No focused masked image input'}
      Paste-Fixture $h ('test-image'.PadRight(128,'x'))
    }
    Capture $Stage
    $names | Set-Content -Encoding UTF8 (Join-Path $EvidenceDir "$Stage-controls.txt")
    if ($button) {
      # Let the initial layout settle. Click once and preserve the resulting
      # foreground, including any unexpected system page, before waiting.
      Start-Sleep -Milliseconds 450
      Click-Visible $button $h
      if ($Stage -eq 'start') {
        $null = Snapshot 'submitted'
      }
    }
    if ($Stage -eq 'recovered') {[System.Windows.Forms.Clipboard]::Clear()}
    Write-Host "PASS visible picker $Stage"
    exit 0
  } while ((Get-Date) -lt $until)
  throw "Picker did not reach $Stage $hint"
} catch {
  $names | Set-Content -Encoding UTF8 (Join-Path $EvidenceDir "$Stage-failed-controls.txt")
  Capture "$Stage-failed"
  throw
}
