param([string]$Exe,[ValidateSet('codex','image')][string]$App,[string]$Label,[string]$EvidenceDir)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../usegoodai-codex-installer/quick-connect/tools/windows_desktop_ready.ps1" -Evidence $EvidenceDir -Library
$sent=$false
$confirmed=$false
$switched=$false
$probeCover=$Label -eq 'codex-1'
$end=(Get-Date).AddSeconds(35)
function Invoke-BrowserClick($button,[IntPtr]$window) {
  try {
    Click-Visible $button $window
    return $true
  } catch {
    # A WSL update dialog can arrive between capture and the hit test.
    # Retry only a click explicitly refused before any input was sent.
    if ($_.Exception.Message -ne 'Refusing input: target not the foreground hit window') {throw}
    $now=Describe (Owner-Root ([DesktopReadyNative]::GetForegroundWindow()))
    if ($now.name -notin @('wsl','WindowsTerminal','OpenConsole') -or $now.title -notmatch 'wsl\.exe') {throw}
    Capture "$Label-blocked"
    $null=Complete-Transient @{foreground=$now}
    return $false
  }
}
function Test-ObscuredButton($button,[IntPtr]$window) {
  # An unrelated topmost window must prevent a click, even if Edge UIA
  # still locates the button. Do not accept a timeout as proof of refusal.
  $r=$button.Current.BoundingRectangle
  $x=[int]($r.X+$r.Width/2)
  $y=[int]($r.Y+$r.Height/2)
  $cover=New-Object System.Windows.Forms.Form
  $cover.Text='Blocked input test'
  $cover.StartPosition='Manual'
  $cover.SetBounds($x-125,$y-60,250,120)
  $cover.TopMost=$true
  $cover.ShowInTaskbar=$false
  try {
    $cover.Show()
    [System.Windows.Forms.Application]::DoEvents()
    Start-Sleep -Milliseconds 450
    Capture "$Label-covered-control"
    $point=New-Object DesktopReadyNative+Point($x,$y)
    if ((Owner-Root ([DesktopReadyNative]::WindowFromPoint($point))) -ne $cover.Handle) {throw 'Negative control failed to cover the browser button'}
    try {
      Invoke-BrowserClick $button $window | Out-Null
    } catch {
      if ($_.Exception.Message -ne 'Refusing input: target not the foreground hit window') {throw}
      Write-Host 'PASS visible negative control prevented browser input'
      return
    }
    throw 'Obscured browser control accepted input'
  } finally {
    $cover.Close()
    $cover.Dispose()
  }
}
try {
  do {
    Start-Sleep -Milliseconds 550
    $handle=Owner-Root ([DesktopReadyNative]::GetForegroundWindow())
    $fg=Describe $handle
    $front=Get-Process -Id $fg.pid -ErrorAction SilentlyContinue
    if ($front.Path -ieq $Exe) {
      if ($sent) {
        Capture "$Label-handler"
        Write-Host "PASS browser clicked $Label and returned to the running helper, native prompt=$confirmed"
        exit 0
      }
      if (!$switched) {
        [System.Windows.Forms.SendKeys]::SendWait('%{TAB}')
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
      if ($titles -notcontains 'Test import keys') {continue}
      $target=@($buttons|Where-Object {$_.Current.Name.Trim() -eq "Import $App"})
      if ($target.Count -ne 1) {continue}
      if ($probeCover) {
        Test-ObscuredButton $target[0] $handle
        $probeCover=$false
        continue # Re-read the foreground window and the current control.
      }
      Capture "$Label-keys"
      $sent=Invoke-BrowserClick $target[0] $handle
    } elseif (!$confirmed -and ($titles -match 'UseGoodAI|usegoodai\.com') -and $titles -contains 'Cancel') {
      $open=@($buttons|Where-Object {$_.Current.Name.Trim() -match '^Open( |$)'})
      if ($open.Count -ne 1) {continue}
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
