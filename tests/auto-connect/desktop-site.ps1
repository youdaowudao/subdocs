param([string]$Exe,[ValidateSet('codex','image')][string]$App,[string]$Label,[string]$EvidenceDir)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../usegoodai-codex-installer/quick-connect/tools/windows_desktop_ready.ps1" -Evidence $EvidenceDir -Library
$buttonText=if ($App -eq 'codex') {'一键导入 Codex'} else {'一键导入生图工具'}
$sent=$false
$confirmed=$false
$dialogSeen=$false
$switched=$false
$probeCover=$Label -eq 'codex-1'
$end=(Get-Date).AddSeconds(35)
function Invoke-BrowserClick($button,[IntPtr]$window) {
  try {
    Click-Visible $button $window
    return $true
  } catch {
    # A newly arriving window can have no title yet. The outer loop
    # will inspect the current foreground and find the actual button
    # again. Retry only a refusal made before sending any mouse input.
    if ($_.Exception.Message -ne 'Refusing input: target not the foreground hit window') {throw}
    $null=Snapshot "$Label-blocked"
    return $false
  }
}
function Test-ObscuredButton($button,[IntPtr]$window) {
  # Bring the real assistant back over the centered Edge button. A
  # window created by a background test process may never be visible.
  $r=$button.Current.BoundingRectangle
  $x=[int]($r.X+$r.Width/2)
  $y=[int]($r.Y+$r.Height/2)
  $helper=Get-Process -ErrorAction SilentlyContinue | Where-Object {
    $_.Path -ieq $Exe -and $_.MainWindowHandle -ne [IntPtr]::Zero
  } | Select-Object -First 1
  if (!$helper) {throw 'Missing helper for the negative control'}
  $cover=$helper.MainWindowHandle
  Assert-VisibleTarget $cover "$Label-cover" {
    Select-HelperTaskbar $cover "$Label-cover"
    if ((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -eq $window) {
      [DesktopReadyNative]::NextWindow()
      Start-Sleep -Milliseconds 800
    }
  }
  Capture "$Label-covered-control"
  $point=New-Object DesktopReadyNative+Point($x,$y)
  if ((Owner-Root ([DesktopReadyNative]::WindowFromPoint($point))) -ne $cover) {throw 'Negative control failed to cover the browser button'}
  if (Invoke-BrowserClick $button $window) {throw 'Obscured browser control accepted input'}
  Write-Host 'PASS visible negative control prevented browser input'
}
try {
  do {
    Start-Sleep -Milliseconds 550
    $handle=Owner-Root ([DesktopReadyNative]::GetForegroundWindow())
    $fg=Describe $handle
    $front=Get-Process -Id $fg.pid -ErrorAction SilentlyContinue
    if ($front.Path -ieq $Exe) {
      if ($sent -and $confirmed) {
        Capture "$Label-handler"
        Write-Host "PASS browser clicked $Label and returned to the running helper, native prompt=$confirmed"
        exit 0
      }
      if (!$switched) {
        [DesktopReadyNative]::NextWindow()
        $switched=$true
      }
      continue
    }
    if ($fg.name -ne 'msedge') {Complete-Transient @{foreground=$fg};continue}
    $panel=[System.Windows.Automation.AutomationElement]::FromHandle($handle)
    $items=@($panel.FindAll($desc,$all) | Where-Object {!$_.Current.IsOffscreen})
    $titles=@($items|ForEach-Object {([string]$_.Current.Name).Trim()})
    $buttons=@($items|Where-Object {$_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -and $_.Current.IsEnabled})
    if (!$sent) {
      if ($titles -notcontains 'API 密钥') {continue}
      $target=@($buttons|Where-Object {([string]$_.Current.Name).Trim() -ceq $buttonText})
      if ($target.Count -ne 1) {continue}
      if ($probeCover) {
        Test-ObscuredButton $target[0] $handle
        $probeCover=$false
        $switched=$false
        continue # Re-read the foreground window and the current control.
      }
      Capture "$Label-keys"
      $sent=Invoke-BrowserClick $target[0] $handle
    } elseif (!$confirmed -and ($titles -match 'UseGoodAI|usegoodai\.com') -and ($titles -contains 'Cancel' -or $titles -contains '取消')) {
      $open=@($buttons|Where-Object {([string]$_.Current.Name).Trim() -match '^(Open( |$)|打开)'})
      if ($open.Count -ne 1) {continue}
      # Edge can expose an enabled button before the prompt accepts clicks.
      # Allow it to settle and locate the visible button again. Click once.
      if (!$dialogSeen) {
        $dialogSeen=$true
        Start-Sleep -Seconds 1
        continue
      }
      Capture "$Label-dialog"
      $confirmed=Invoke-BrowserClick $open[0] $handle
    }
  } while ((Get-Date) -lt $end)
  throw "Browser handoff incomplete for $Label (button=$sent, prompt=$confirmed)"
} catch {
  Capture "$Label-site-failure"
  $titles | Where-Object {$_ -notmatch 'test-(image|codex)|usegoodai://'} | Set-Content -Encoding UTF8 "$EvidenceDir/$Label-site.txt"
  throw
}
