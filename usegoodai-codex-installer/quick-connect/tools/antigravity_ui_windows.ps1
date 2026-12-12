$ErrorActionPreference='Stop'
if($env:AGY_TEST_PROMPT -notmatch '^test-[0-9]+$' -or $env:AGY_TEST_REPLY -notmatch '^Response [2-9]{8}$'){throw 'Missing unique synthetic App test markers'}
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
# A runner prompt can appear while inspecting UIA. Recover only a
# rejected pre-click. Never repeat a click that was already sent.
function Click-AppControl($control, [string]$label) {
 try {Click-Visible $control $h}
 catch {
  $state=Snapshot "$label-blocked"
  if($_.Exception.Message -ne 'Refusing input: target not the foreground hit window'){throw}
  Assert-Session $state
  Assert-VisibleTarget $h "$label-retry"
  try {Click-Visible $control $h}
  catch {Snapshot "$label-still-blocked" | Out-Null;throw}
 }
}
Manifest 'controls-before'
$new=App-Nodes|Where-Object {$_.Current.Name -match '^New Conversation$' -and -not $_.Current.IsOffscreen -and $_.Current.IsEnabled}|Select-Object -First 1
if($new){Click-AppControl $new "new-conversation";Start-Sleep -Seconds 2}
# Find the actual visible composer rather than assuming a blind screen point.
$composer=App-Nodes|Where-Object {$_.Current.IsEnabled -and -not $_.Current.IsOffscreen -and ($_.Current.Name -like '*Ask anything*' -or ($_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Edit -and $_.Current.BoundingRectangle.Y -gt ($r.Top+($r.Bottom-$r.Top)*0.5)))}|Select-Object -First 1
if($composer){
 $initial=$composer.Current.BoundingRectangle
 $cx=[int]($initial.X+$initial.Width/2); $cy=[int]($initial.Y+$initial.Height/2)
 Click-AppControl $composer "composer"
}else{
 Capture 'composer-screen';$screen=Read-PrivacyScreen (Join-Path $Evidence 'composer-screen.png');$screen.text|Set-Content -Encoding UTF8 (Join-Path $Evidence 'composer-screen.txt')
 # Windows 10 OCR can see only the trailing “@ to mention, / for actions”
 # part of the same placeholder. Never click a guessed screen coordinate.
 if($screen.text -match 'Ask\s*anything'){$anchor='^Ask$'}
 elseif($screen.text -match 'mention\s*,?\s*/\s*for\s*actions'){$anchor='^mention,?$'}
 else{throw 'Actual conversation input not visible (may be login or welcome screen)'}
 $ask=@($screen.words|Where-Object {$_.Text -match $anchor -and $_.BoundingRect.Y -gt ($r.Top+($r.Bottom-$r.Top)*0.5)})
 if($ask.Count -ne 1){throw 'Visible composer location ambiguous'}
 $b=$ask[0].BoundingRect
 $cx=[int]($b.X+$b.Width/2); $cy=[int]($b.Y+$b.Height/2)
 Click-PrivacyPoint $cx $cy $h
}
if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){
 Assert-VisibleTarget $h 'composer-refocus'
 if($composer){Click-Visible $composer $h}else{Click-PrivacyPoint ([int]($b.X+$b.Width/2)) ([int]($b.Y+$b.Height/2)) $h}
}
$focused=[System.Windows.Automation.AutomationElement]::FocusedElement
$fp=Get-Process -Id $focused.Current.ProcessId -ErrorAction SilentlyContinue
if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'Conversation input lost real foreground'}
$focusProven=($fp.ProcessName -eq 'Antigravity' -and $focused.Current.IsKeyboardFocusable)
Write-Host "App visible input clicked; accessible keyboard focus=$focusProven"
Paste-Fixture $h $env:AGY_TEST_PROMPT
Capture 'prompt-entered'
if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){
 Assert-VisibleTarget $h 'app-submit'
 # The placeholder element disappears as soon as a character is entered.
 # Hit-test its original visible position again, then verify the exact draft.
 Click-PrivacyPoint $cx $cy $h
 Capture 'prompt-recovered'
 if((Read-PrivacyScreen (Join-Path $Evidence 'prompt-recovered.png')).text -notlike ('*'+$env:AGY_TEST_PROMPT+'*')){ throw 'Cannot confirm pending prompt after restoring App foreground' }
}
if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'App lost foreground before submit'}
[DesktopReadyNative]::PressKey(13)
$replySeen=$false
for($i=0;$i -lt 35;$i++){
 Start-Sleep -Seconds 1
 if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){Assert-VisibleTarget $h 'reply-wait'}
 foreach($node in (App-Nodes)){
  try {
   if(-not $node.Current.IsOffscreen -and $node.Current.Name -like ('*'+$env:AGY_TEST_REPLY+'*')){$replySeen=$true;break}
   $value=$null;if(-not $node.Current.IsOffscreen -and $node.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern,[ref]$value) -and $value.Current.Value -like ('*'+$env:AGY_TEST_REPLY+'*')){$replySeen=$true;break}
  } catch {}
 }
 if($replySeen){break}
 if($i % 5 -eq 4){
  Capture 'reply-check'
  $ocr=Read-PrivacyScreen (Join-Path $Evidence 'reply-check.png')
  $ocr.text | Set-Content -Encoding UTF8 (Join-Path $Evidence 'reply-check.txt')
  if(($ocr.text -replace '\s','').Contains(($env:AGY_TEST_REPLY -replace '\s',''))){$replySeen=$true;break}
 }
}
Manifest 'controls-after'
for($i=0;$i -lt 4;$i++){
 Assert-VisibleTarget $h 'reply-visible'
 $s=Snapshot 'app-reply'
 if($s.foreground.pid -eq $window.Id -and $s.center.pid -eq $window.Id){break}
 Capture "interrupted-reply-$i"
 Complete-Transient $s
}
if($s.foreground.pid -ne $window.Id -or $s.center.pid -ne $window.Id -or -not $replySeen){throw 'Response marker not proven in actual foreground App window'}
@{foreground=$true;prompt=$env:AGY_TEST_PROMPT;reply=$env:AGY_TEST_REPLY;actualVisibleReply=$true;accessibleFocus=$focusProven}|ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $Evidence 'app-proof.json')
if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'App lost foreground before close'}
[DesktopReadyNative]::PressAltKey(0x73)
$until=(Get-Date).AddSeconds(30)
while((Get-Date) -lt $until){$window.Refresh();if($window.HasExited -or $window.MainWindowHandle -eq 0){break};Start-Sleep -Seconds 1}
$window.Refresh();if(-not $window.HasExited -and $window.MainWindowHandle -ne 0){throw 'App did not close through its ordinary window command'}
Write-Host 'Actual foreground App accepted keyboard input and showed the unique mock reply; normal window close confirmed'
