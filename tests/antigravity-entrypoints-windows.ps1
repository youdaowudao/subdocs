param([Parameter(Mandatory=$true)][string]$Exe,[Parameter(Mandatory=$true)][string]$Evidence)
$ErrorActionPreference='Stop'
$exePath=(Resolve-Path $Exe).Path
$repo=Split-Path $PSScriptRoot -Parent
. "$repo/usegoodai-codex-installer/quick-connect/tools/windows_desktop_ready.ps1" -Evidence $Evidence -Library
$env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS='--force-renderer-accessibility'
$names=@('AGY_LLM_GATEWAY_URL','AGY_LLM_GATEWAY_API_KEY','AGY_LLM_GATEWAY_WIRE_PROTOCOL','AGY_LLM_GATEWAY_MODELS')
$profile=Join-Path $env:APPDATA 'UseGoodAI/Antigravity/connection.json'
foreach($n in $names){if([Environment]::GetEnvironmentVariable($n,'User')){throw 'Refusing preexisting gateway settings'}}
if(Test-Path $profile){throw 'Refusing preexisting helper profile'}
function Wait-Condition([scriptblock]$check,[string]$description,[int]$seconds=50){
 $until=(Get-Date).AddSeconds($seconds);while((Get-Date)-lt $until){$v=& $check;if($v){return $v};Start-Sleep -Milliseconds 200};throw "Timed out: $description"
}
function Current-Helper {Get-Process -ErrorAction SilentlyContinue|Where-Object {$_.Path -ieq $exePath -and $_.MainWindowHandle -ne [IntPtr]::Zero}|Select-Object -First 1}
function Nodes { $p=Current-Helper;if($p){$w=[System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle);@($w.FindAll($desc,$all))} }
function Wait-Name([string]$name){Wait-Condition {Nodes|Where-Object {$_.Current.Name -ceq $name}|Select-Object -First 1} $name}
function Scroll-Helper([int]$delta,[string]$label){
 $p=Current-Helper;Assert-VisibleTarget $p.MainWindowHandle $label
 $r=New-Object DesktopReadyNative+Rect;[void][DesktopReadyNative]::GetWindowRect($p.MainWindowHandle,[ref]$r)
 $x=[int](($r.Left+$r.Right)/2);$y=[int](($r.Top+$r.Bottom)/2)
 if((Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y))))) -ne $p.MainWindowHandle){throw 'Scroll target obscured'}
 [void][DesktopReadyNative]::SetCursorPos($x,$y)
 $data=[BitConverter]::ToUInt32([BitConverter]::GetBytes($delta),0)
 [DesktopReadyNative]::mouse_event(0x800,0,0,$data,[UIntPtr]::Zero)
 Start-Sleep -Milliseconds 650
}
function Real-Click($element,[string]$label){
 $name=$element.Current.Name
 if($name -eq '恢复接入前设置'){
   # WebView accessibility can expose the button even while the scrolling
   # page clips it. Move the actual visible page down before hit testing.
   Scroll-Helper -960 "$label-scroll"
   $element=Wait-Name $name
 }
 $p=Current-Helper;Assert-VisibleTarget $p.MainWindowHandle $label
 Click-Visible $element $p.MainWindowHandle
}

function Assert-Registry([string]$fixture,[string]$key){
 $actual=@($names|ForEach-Object {[Environment]::GetEnvironmentVariable($_,'User')}); $expected=@('http://127.0.0.1:19481',$key,'genai','gemini-3.8-flash')
 for($i=0;$i -lt $names.Count;$i++){if($actual[$i] -cne $expected[$i]){throw "Registry mismatch: $fixture $($names[$i])"}}
 if(-not (Test-Path $profile)){throw 'Missing persisted profile'}
 @{fixture=$fixture;allFourValuesMatched=$true;profileExists=$true}|ConvertTo-Json|Set-Content -Encoding utf8 (Join-Path $Evidence "$fixture-registry.json")
}
function Assert-Restored([string]$fixture){
 foreach($n in $names){if([Environment]::GetEnvironmentVariable($n,'User')){throw "Restore did not remove managed $n"}}
 if(Test-Path $profile){throw 'Restore did not remove helper profile'}
 @{fixture=$fixture;registryRestored=$true;profileRemoved=$true}|ConvertTo-Json|Set-Content -Encoding utf8 (Join-Path $Evidence "$fixture-restored.json")
}
function Screen-Helper([string]$label){$p=Current-Helper;Assert-VisibleTarget $p.MainWindowHandle $label;Start-Sleep -Milliseconds 400;Capture $label}
function Stop-TestHelper {Get-Process -ErrorAction SilentlyContinue|Where-Object {$_.Path -ieq $exePath}|ForEach-Object {if($_.MainWindowHandle -ne [IntPtr]::Zero){$_.CloseMainWindow()|Out-Null}};Start-Sleep -Seconds 2;Get-Process -ErrorAction SilentlyContinue|Where-Object {$_.Path -ieq $exePath}|Stop-Process -ErrorAction SilentlyContinue}
function Command-Entry([string]$action,[string]$key=''){
 $stdin=Join-Path $Evidence 'synthetic-stdin.txt'
 $stdout=Join-Path $Evidence "command-$action.txt";$stderr=Join-Path $Evidence "command-$action-error.txt"
 $bat=Join-Path $Evidence 'command-fixture.cmd'
 # Use ordinary cmd file redirection (already proved to send the fixture
 # correctly), and propagate the actual GUI-subsystem EXE exit code from
 # the command file. No synthetic credential appears in process arguments.
 $key|Set-Content -Encoding ascii $stdin
 @('@echo off',('"{0}" --antigravity {1} < "{2}" > "{3}" 2> "{4}"' -f $exePath,$action,$stdin,$stdout,$stderr),'exit /b %ERRORLEVEL%')|Set-Content -Encoding ascii $bat
 $info=New-Object System.Diagnostics.ProcessStartInfo
 $info.FileName=$env:ComSpec;$info.Arguments='/d /s /c ""'+$bat+'""';$info.UseShellExecute=$false
 $p=[System.Diagnostics.Process]::Start($info)
 try{
  if(-not $p.WaitForExit(30000)){$p.Kill();throw 'Command did not exit'}
  $code=$p.ExitCode
  @{action=$action;exitCode=$code}|ConvertTo-Json|Set-Content -Encoding utf8 (Join-Path $Evidence "command-$action-exit.json")
  if($code -ne 0){throw "Command $action exit $code"}
 }finally{$p.Dispose();Remove-Item $stdin,$bat -ErrorAction SilentlyContinue}
}
$server=$null
try {
 $server=Start-Process python -ArgumentList @('"'+(Join-Path $PSScriptRoot 'antigravity-entrypoints-mock.py')+'"','"'+$Evidence+'"') -WindowStyle Hidden -PassThru
 Wait-Condition {Test-Path (Join-Path $Evidence 'server-ready')} 'mock gateway' | Out-Null
 Start-Process $exePath
 Wait-Condition {Current-Helper} 'actual helper window'|Out-Null
 Dismiss-QuickPicker (Current-Helper).MainWindowHandle 'gateway'
 Real-Click (Wait-Name 'Antigravity') 'antigravity-tab'
 Wait-Name '一键接入' | Out-Null
 Screen-Helper 'ui-before'
 Real-Click (Wait-Name '手动粘贴 Key') 'manual-entry';Screen-Helper 'manual-open'
 $keyEntry=Wait-Name '粘贴 API Key';Real-Click $keyEntry 'key-input';Set-Clipboard -Value 'sk-fake-ui-entry';[System.Windows.Forms.SendKeys]::SendWait('^v');Start-Sleep -Milliseconds 350
 Real-Click (Wait-Name '一键连接') 'connect-click'
 Wait-Name '已接入 UseGoodAI' | Out-Null
 Assert-Registry 'ui' 'sk-fake-ui-entry';Screen-Helper 'ui-connected'
 Real-Click (Wait-Name '恢复接入前设置') 'restore-click';Wait-Condition {-not (Nodes|Where-Object {$_.Current.Name -eq '已接入 UseGoodAI'}) -and (Nodes|Where-Object {$_.Current.Name -eq '网站密钥页 ↗'})} 'restored gateway' | Out-Null;Assert-Restored 'ui';Scroll-Helper 960 'ui-restored-scroll';Screen-Helper 'ui-restored'
 # Genuine Windows custom protocol entry; ensure it is our disposable test helper.
 $registration=(Get-Item 'HKCU:\Software\Classes\usegoodai\shell\open\command').GetValue('')
 if($registration -notlike ('*'+$exePath+'*')){throw 'Unexpected protocol registration'}
 Start-Process 'usegoodai://import?v=2&app=antigravity&key=sk-fake-web-entry&name=Actions'
 Wait-Name '已接入 UseGoodAI' | Out-Null
 Assert-Registry 'web' 'sk-fake-web-entry';Scroll-Helper 960 'web-connected-scroll';Screen-Helper 'web-connected'
 Real-Click (Wait-Name '恢复接入前设置') 'web-restore-click';Wait-Condition {-not (Nodes|Where-Object {$_.Current.Name -eq '已接入 UseGoodAI'}) -and (Nodes|Where-Object {$_.Current.Name -eq '网站密钥页 ↗'})} 'restored gateway' | Out-Null;Assert-Restored 'web'
 Stop-TestHelper
 Command-Entry 'connect' 'sk-fake-command-entry';Assert-Registry 'command' 'sk-fake-command-entry'
 Command-Entry 'status';Command-Entry 'restore';Assert-Restored 'command'
 $records=@(Get-Content (Join-Path $Evidence 'mock-requests.jsonl')|ForEach-Object {$_|ConvertFrom-Json})
 foreach($fixture in @('ui','web','command')){if(-not @($records|Where-Object {$_.fixture -eq $fixture -and $_.accepted -and $_.path -eq '/v1beta/models'}).Count){throw "Missing original method gateway request $fixture"}}
 @{passed=$true;ui=$true;webProtocol=$true;command=$true;syntheticFixture=$true}|ConvertTo-Json|Set-Content -Encoding utf8 (Join-Path $Evidence 'result.json')
} catch {Capture 'entrypoint-failure'; throw} finally {Stop-TestHelper;if(Test-Path $profile){try{Command-Entry 'restore'}catch{}};if($server -and -not $server.HasExited){Stop-Process -Id $server.Id -ErrorAction SilentlyContinue}}
