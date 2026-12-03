$ErrorActionPreference='Stop'
if($env:AGY_TEST_PROMPT -notmatch '^test-[0-9]+$' -or $env:AGY_TEST_REPLY -notmatch '^EXPLORER_NATIVE_GATEWAY_OK_[0-9]+$'){throw 'Missing unique synthetic App test markers'}
. "$PSScriptRoot/windows_desktop_ready.ps1" -Evidence $env:AGY_TEST_EVIDENCE -Library
$window=$null
for($i=0;$i -lt 60;$i++){
 $window=Get-Process -Name Antigravity -ErrorAction SilentlyContinue|Where-Object {$_.MainWindowHandle -ne 0}|Select-Object -First 1
 if($window){break};Start-Sleep -Seconds 1
}
if(-not $window){throw 'No actual Antigravity window'}
Start-Sleep -Seconds 8
$h=$window.MainWindowHandle
$s=Snapshot 'app-before';Assert-Session $s;Complete-Transient $s;Activate-VisibleWindow $h
if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'Actual App did not become the interactive foreground window; no input sent'}
$r=New-Object DesktopReadyNative+Rect;[void][DesktopReadyNative]::GetWindowRect($h,[ref]$r)
$ui=[System.Windows.Automation.AutomationElement]::FromHandle($h)
function App-Nodes { @($ui.FindAll($desc,$all)) }
function Manifest([string]$name){App-Nodes|ForEach-Object {Element-Info $_}|ConvertTo-Json -Depth 5|Set-Content -Encoding UTF8 (Join-Path $Evidence "$name.json")}
Manifest 'controls-before'
$new=App-Nodes|Where-Object {$_.Current.Name -match '^New Conversation$' -and -not $_.Current.IsOffscreen -and $_.Current.IsEnabled}|Select-Object -First 1
if($new){Click-Visible $new $h;Start-Sleep -Seconds 2}
# Find the actual visible composer rather than assuming a blind screen point.
$composer=App-Nodes|Where-Object {$_.Current.IsEnabled -and -not $_.Current.IsOffscreen -and ($_.Current.Name -like '*Ask anything*' -or ($_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Edit -and $_.Current.BoundingRectangle.Y -gt ($r.Top+($r.Bottom-$r.Top)*0.5)))}|Select-Object -First 1
if(-not $composer){Capture 'composer-not-found';throw 'Actual conversation input not accessible (may be a login or welcome screen)'}
Click-Visible $composer $h
$focused=[System.Windows.Automation.AutomationElement]::FocusedElement
$fp=Get-Process -Id $focused.Current.ProcessId -ErrorAction SilentlyContinue
if($fp.ProcessName -ne 'Antigravity' -or -not $focused.Current.IsKeyboardFocusable -or (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'Conversation input did not receive real keyboard focus'}
[System.Windows.Forms.SendKeys]::SendWait($env:AGY_TEST_PROMPT);Start-Sleep -Milliseconds 600;Capture 'prompt-entered'
if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'App lost foreground before submit'}
[System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
$replySeen=$false
for($i=0;$i -lt 35;$i++){
 Start-Sleep -Seconds 1
 if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'App lost foreground while awaiting reply'}
 foreach($node in (App-Nodes)){
  try {
   if(-not $node.Current.IsOffscreen -and $node.Current.Name -like ('*'+$env:AGY_TEST_REPLY+'*')){$replySeen=$true;break}
   $value=$null;if($node.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern,[ref]$value) -and $value.Current.Value -like ('*'+$env:AGY_TEST_REPLY+'*')){$replySeen=$true;break}
  } catch {}
 }
 if($replySeen){break}
}
Manifest 'controls-after';$s=Snapshot 'app-reply'
if($s.foreground.pid -ne $window.Id -or -not $replySeen){throw 'Response marker not proven in actual foreground App window'}
@{foreground=$true;prompt=$env:AGY_TEST_PROMPT;reply=$env:AGY_TEST_REPLY;accessibleReply=$true}|ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $Evidence 'app-proof.json')
[System.Windows.Forms.SendKeys]::SendWait('%{F4}')
$until=(Get-Date).AddSeconds(30)
while((Get-Date) -lt $until){$window.Refresh();if($window.HasExited -or $window.MainWindowHandle -eq 0){break};Start-Sleep -Seconds 1}
$window.Refresh();if(-not $window.HasExited -and $window.MainWindowHandle -ne 0){throw 'App did not close through its ordinary window command'}
Write-Host 'Actual foreground App accepted keyboard input and showed the unique mock reply; normal window close confirmed'
