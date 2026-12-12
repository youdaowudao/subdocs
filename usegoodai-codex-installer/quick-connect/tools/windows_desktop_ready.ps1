# Windows desktop readiness experiment. Test-only: never shipped with the helper.
param([Parameter(Mandatory=$true)][string]$Evidence, [switch]$ProbeChild, [string]$Nonce, [switch]$Library)
$ErrorActionPreference='Stop'
# Explorer children intentionally do not inherit the job's environment. The child only renders a synthetic form.
if (-not $ProbeChild -and $env:GITHUB_ACTIONS -ne 'true') {throw 'Disposable Actions runner only'}
if ((Get-CimInstance Win32_OperatingSystem).ProductType -ne 1) {throw 'Windows desktop only'}
Add-Type -AssemblyName System.Windows.Forms,System.Drawing,UIAutomationClient,UIAutomationTypes
New-Item -ItemType Directory -Force $Evidence | Out-Null
if ($ProbeChild) {
  if ($Nonce -notmatch '^[a-f0-9]{12}$') {throw 'Invalid synthetic probe'}
  $form=New-Object System.Windows.Forms.Form
  $form.Text="UseGoodAI Desktop Probe $Nonce"; $form.StartPosition='CenterScreen'; $form.Width=560; $form.Height=290
  $label=New-Object System.Windows.Forms.Label; $label.Text='Desktop readiness: click the button and type the test marker'; $label.SetBounds(20,20,510,40)
  $button=New-Object System.Windows.Forms.Button; $button.Text='Probe click'; $button.SetBounds(20,75,150,44)
  $edit=New-Object System.Windows.Forms.TextBox; $edit.SetBounds(20,140,490,35)
  $status=New-Object System.Windows.Forms.Label; $status.SetBounds(20,188,500,35); $status.Text='Waiting for input'
  $script:click=$false; $script:mouseXY=@()
  $probeExecutionPolicy = Get-ExecutionPolicy
  function Write-Result { $point=$edit.PointToScreen(([System.Drawing.Point]::new([int]($edit.Width/2),[int]($edit.Height/2)))); @{pid=$PID;clicked=$script:click;mouseXY=$script:mouseXY;text=$edit.Text;editCenter=@($point.X,$point.Y);editFocused=$edit.Focused;executionPolicy=[string]$probeExecutionPolicy} | ConvertTo-Json -Compress | Set-Content -Encoding UTF8 (Join-Path $Evidence 'probe-result.json') }
  $button.Add_MouseDown({param($sender,$e) $script:click=$true; $script:mouseXY=@($e.X,$e.Y); $status.Text='Mouse event received'; $edit.Focus() | Out-Null; Write-Result})
  $edit.Add_TextChanged({Write-Result})
  $form.Controls.AddRange(@($label,$button,$edit,$status)); $form.Add_Shown({Write-Result})
  [System.Windows.Forms.Application]::Run($form)
  exit
}
Add-Type @"
using System;using System.Text;using System.Collections.Generic;using System.Runtime.InteropServices;
public class DesktopReadyNative {
 [StructLayout(LayoutKind.Sequential)] public struct Point {public int X,Y;public Point(int x,int y){X=x;Y=y;}}
 [StructLayout(LayoutKind.Sequential)] public struct Rect {public int Left,Top,Right,Bottom;}
 public delegate bool Enumerator(IntPtr h,IntPtr l);
 [DllImport("user32.dll")] static extern bool EnumWindows(Enumerator cb,IntPtr l);
 [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(Point p);
 [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr h,uint f);
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h,StringBuilder s,int n);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder s,int n);
 [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h,int n);
 [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h,out Rect r);
 [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h,int a,out int value,int size);
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
 [DllImport("user32.dll")] public static extern void mouse_event(uint f,uint x,uint y,uint d,UIntPtr e);
 [DllImport("user32.dll")] static extern void keybd_event(byte key,byte scan,uint flags,UIntPtr extra);
 [DllImport("user32.dll")] static extern uint MapVirtualKey(uint code,uint mapType);
 [DllImport("kernel32.dll")] public static extern uint WTSGetActiveConsoleSessionId();
 [DllImport("user32.dll",SetLastError=true)] static extern IntPtr OpenInputDesktop(uint flags,bool inherit,uint access);
 [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
 [DllImport("user32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool GetUserObjectInformation(IntPtr h,int i,StringBuilder s,int len,out int needed);
 public static long[] Windows(){var list=new List<long>();EnumWindows((h,l)=>{if(IsWindowVisible(h))list.Add(h.ToInt64());return true;},IntPtr.Zero);return list.ToArray();}
 public static int Owner(IntPtr h){uint p;GetWindowThreadProcessId(h,out p);return (int)p;}
 public static string Title(IntPtr h){var s=new StringBuilder(512);GetWindowText(h,s,s.Capacity);return s.ToString();}
 public static string Class(IntPtr h){var s=new StringBuilder(256);GetClassName(h,s,s.Capacity);return s.ToString();}
 public static bool Topmost(IntPtr h){return (GetWindowLong(h,-20)&8)!=0;}
 public static bool Cloaked(IntPtr h){int v;return DwmGetWindowAttribute(h,14,out v,4)==0&&v!=0;}
 public static string InputDesktop(){var h=OpenInputDesktop(0,false,1);if(h==IntPtr.Zero)return "unavailable";try{var s=new StringBuilder(256);int n;return GetUserObjectInformation(h,2,s,s.Capacity*2,out n)?s.ToString():"unknown";}finally{CloseDesktop(h);}}
 public static void Click(int x,int y){SetCursorPos(x,y);mouse_event(2,0,0,0,UIntPtr.Zero);mouse_event(4,0,0,0,UIntPtr.Zero);}
 public static void PressKey(byte key) {
   byte scan = (byte)MapVirtualKey(key,0);
   keybd_event(key,scan,0,UIntPtr.Zero);
   keybd_event(key,scan,2,UIntPtr.Zero);
 }
 // Alt+Esc cycles between windows. Alt+Tab can cycle between two tabs of
 // Edge on Windows 10, leaving the entire helper obscured.
 public static void NextWindow() { PressAltKey(0x1b); }
 public static void PressAltKey(byte key) {
   byte alt = 0x12, scan = (byte)MapVirtualKey(alt,0);
   keybd_event(alt,scan,0,UIntPtr.Zero);
   try { PressKey(key); } finally { keybd_event(alt,scan,2,UIntPtr.Zero); }
 }
 public static void TypeDigits(string digits) {
   foreach (char digit in digits) PressKey((byte)digit);
 }
 public static void Paste() {
   byte ctrl = 0x11, scan = (byte)MapVirtualKey(ctrl,0);
   keybd_event(ctrl,scan,0,UIntPtr.Zero);
   try { PressKey(0x56); } finally { keybd_event(ctrl,scan,2,UIntPtr.Zero); }
 }
}
"@
function Capture([string]$name) {
  $bounds=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $bmp=New-Object System.Drawing.Bitmap($bounds.Width,$bounds.Height); $g=[System.Drawing.Graphics]::FromImage($bmp)
  try {$g.CopyFromScreen($bounds.X,$bounds.Y,0,0,$bmp.Size);$bmp.Save((Join-Path $Evidence "$name.png"))} finally {$g.Dispose();$bmp.Dispose()}
}
function Describe([IntPtr]$h) {
  $ownerId=[DesktopReadyNative]::Owner($h); $proc=Get-Process -Id $ownerId -ErrorAction SilentlyContinue
  $r=New-Object DesktopReadyNative+Rect; [void][DesktopReadyNative]::GetWindowRect($h,[ref]$r)
  @{hwnd=$h.ToInt64();pid=$ownerId;name=$proc.ProcessName;session=$proc.SessionId;title=[DesktopReadyNative]::Title($h);class=[DesktopReadyNative]::Class($h);topmost=[DesktopReadyNative]::Topmost($h);cloaked=[DesktopReadyNative]::Cloaked($h);rect=@($r.Left,$r.Top,$r.Right,$r.Bottom)}
}
$root=[System.Windows.Automation.AutomationElement]::RootElement
$scope=[System.Windows.Automation.TreeScope]::Children; $desc=[System.Windows.Automation.TreeScope]::Descendants; $all=[System.Windows.Automation.Condition]::TrueCondition
function Element-Info($e) {try { @{name=$e.Current.Name;class=$e.Current.ClassName;pid=$e.Current.ProcessId;hwnd=$e.Current.NativeWindowHandle;type=$e.Current.ControlType.ProgrammaticName;patterns=@($e.GetSupportedPatterns()|ForEach-Object {$_.ProgrammaticName})} } catch { @{error=$_.Exception.GetType().Name} }}
function Snapshot([string]$name) {
  $bounds=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $center=New-Object DesktopReadyNative+Point([int]($bounds.X+$bounds.Width/2),[int]($bounds.Y+$bounds.Height/2))
  $windows=@([DesktopReadyNative]::Windows()|ForEach-Object {Describe ([IntPtr]$_)})
  $ui=@($root.FindAll($scope,$all)|ForEach-Object {Element-Info $_})
  $result=@{time=(Get-Date).ToUniversalTime().ToString('o');session=(Get-Process -Id $PID).SessionId;console=[DesktopReadyNative]::WTSGetActiveConsoleSessionId();desktop=[DesktopReadyNative]::InputDesktop();foreground=(Describe ([DesktopReadyNative]::GetForegroundWindow()));center=(Describe ([DesktopReadyNative]::WindowFromPoint($center)));windows=$windows;uia=$ui}
  $result|ConvertTo-Json -Depth 8|Set-Content -Encoding UTF8 (Join-Path $Evidence "$name.json")
  Capture $name
  Write-Host "$name session=$($result.session) console=$($result.console) desktop=$($result.desktop) foreground=$($result.foreground.name) center=$($result.center.name)"
  return $result
}
function Assert-Session($s) {
  if ($s.session -eq 0 -or $s.session -ne $s.console -or $s.desktop -ne 'Default' -or -not @($s.windows|Where-Object {$_.name -eq 'explorer' -and $_.session -eq $s.session}).Count) {throw 'Runner does not have the active ordinary desktop/session'}
}
function Owner-Root([IntPtr]$h) {if($h -eq [IntPtr]::Zero){return $h};[DesktopReadyNative]::GetAncestor($h,2)}
function Privacy-Page($s) {
  # Look through the desktop roots belonging to the visible First Sign-in UI,
  # not just the HWND returned by GetForegroundWindow().
  $known=@('WWAHost','UserOOBEBroker','CloudExperienceHostBroker','CloudExperienceHost')
  $pids=@($s.windows | Where-Object {$_.name -in $known -and -not $_.cloaked}|ForEach-Object {$_.pid})
  foreach ($e in $root.FindAll($scope,$all)) {
    if ($e.Current.ProcessId -notin $pids -and $e.Current.Name -notmatch 'Choose privacy settings for your device') {continue}
    $items=@($e)+@($e.FindAll($desc,$all))
    if (@($items|Where-Object {$_.Current.Name -match 'Choose privacy settings for your device'}).Count) {return @{root=$e;items=$items}}
  }
  return $null
}
function Paste-Fixture([IntPtr]$owner, [string]$text) {
  # Use the same native keyboard path as the desktop probe. Only synthetic
  # input goes on this disposable VM's clipboard. Never echo its contents.
  if (!$text) {throw 'Missing test input'}
  [System.Windows.Forms.Clipboard]::SetText($text)
  if ([System.Windows.Forms.Clipboard]::GetText() -cne $text) {throw 'Clipboard readback failed'}
  if ((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $owner) {throw 'Target lost focus before paste'}
  [DesktopReadyNative]::Paste()
  Start-Sleep -Milliseconds 850
  if ((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $owner) {throw 'Target lost focus while pasting'}
}
function Click-Visible($e,[IntPtr]$owner) {
  $r=$e.Current.BoundingRectangle
  if ($e.Current.IsOffscreen -or -not $e.Current.IsEnabled -or $r.Width -le 0 -or $r.Height -le 0) {throw 'Control is not visible/enabled'}
  $x=[int]($r.X+$r.Width/2);$y=[int]($r.Y+$r.Height/2)
  $hit=Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y))))
  if ($hit -ne $owner -or (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $owner) {throw 'Refusing input: target not the foreground hit window'}
  [DesktopReadyNative]::Click($x,$y)
  Start-Sleep -Milliseconds 400
}
# The system's web-hosted wizard can expose no accessible child controls.
# In that case use the installed OS OCR on the actual screen, not guessed
# coordinates. Only act on a recognized privacy page and its visible controls.
function Read-PrivacyScreen([string]$imagePath) {
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $null=[Windows.Storage.StorageFile,Windows.Storage,ContentType=WindowsRuntime]
  $null=[Windows.Storage.Streams.IRandomAccessStreamWithContentType,Windows.Storage.Streams,ContentType=WindowsRuntime]
  $null=[Windows.Graphics.Imaging.BitmapDecoder,Windows.Graphics.Imaging,ContentType=WindowsRuntime]
  $null=[Windows.Graphics.Imaging.SoftwareBitmap,Windows.Graphics.Imaging,ContentType=WindowsRuntime]
  $null=[Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime]
  $null=[Windows.Media.Ocr.OcrResult,Windows.Foundation,ContentType=WindowsRuntime]
  $asTask=[System.WindowsRuntimeSystemExtensions].GetMethods()|Where-Object {$_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'}|Select-Object -First 1
  function Await-Result($operation,[Type]$type) {$t=$asTask.MakeGenericMethod($type).Invoke($null,@($operation));$t.Wait();return $t.Result}
  $engine=[Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
  if(-not $engine){throw 'Windows OCR language unavailable'}
  $f=Await-Result ([Windows.Storage.StorageFile]::GetFileFromPathAsync($imagePath)) ([Windows.Storage.StorageFile]);$stream=Await-Result ($f.OpenReadAsync()) ([Windows.Storage.Streams.IRandomAccessStreamWithContentType])
  try {$decoder=Await-Result ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder]);$bitmap=Await-Result ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap]);try {$r=Await-Result ($engine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult]); return @{text=$r.Text;words=@($r.Lines|ForEach-Object {$_.Words})}} finally {$bitmap.Dispose()}} finally {$stream.Dispose()}
}
function Click-PrivacyPoint([int]$x,[int]$y,[IntPtr]$owner) {
  $hit=Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y))))
  if($hit -ne $owner -or (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $owner){throw 'Privacy click refuses non-foreground or obscured target'}
  [DesktopReadyNative]::Click($x,$y);Start-Sleep -Milliseconds 650
}
function Complete-PrivacyPageByScreen($s,[int]$page) {
  $owner=Owner-Root ([DesktopReadyNative]::GetForegroundWindow())
  if($s.foreground.name -notin @('WWAHost','UserOOBEBroker','CloudExperienceHostBroker','CloudExperienceHost') -or $owner -eq [IntPtr]::Zero){throw 'Cannot safely identify the foreground privacy host'}
  $name="privacy-ocr-$page";Capture $name;$path=Join-Path $Evidence "$name.png";$r=Read-PrivacyScreen $path
  if($r.text -notmatch 'Choose privacy settings for your device'){throw 'Screenshot OCR did not recognize the exact system privacy page'}
  $r.text|Set-Content -Encoding UTF8 (Join-Path $Evidence "$name.txt")
  # The tiny Yes/No labels are omitted by OCR, and changing an option
  # reflows the explanation and moves the remaining switches. Find the
  # visible blue switch shape anew after each ordinary click. Text and size
  # checks restrict this fallback to the two observed system privacy pages.
  $bounds=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  if($bounds.Width -ne 1024 -or $bounds.Height -ne 768){throw 'Unknown privacy page geometry'}
  if(-not (($r.text -match 'Location' -and $r.text -match 'Find my device' -and $r.text -match 'Inking & typing') -or ($r.text -match 'Personalized offers' -and $r.text -match 'diagnostic data' -and $r.text -match 'Accept'))){throw 'Unknown privacy options'}
  function Find-BlueSwitches([string]$file){
    $bmp=[System.Drawing.Bitmap]::FromFile($file); $points=@();$first=-1
    try {
      for($y=245;$y -le 610;$y++){
        $blue=$true
        foreach($x in @(557,565,575)){$c=$bmp.GetPixel($x,$y);if(-not ($c.B -gt 130 -and $c.R -lt 100 -and $c.B -gt ($c.G+25))){$blue=$false;break}}
        if($blue -and $first -eq -1){$first=$y}
        if(-not $blue -and $first -ge 0){$height=$y-$first;if($height -ge 9 -and $height -le 23){$points+=([int](($y+$first-1)/2))};$first=-1}
      }
    } finally {$bmp.Dispose()}
    return $points
  }
  for($i=0;$i -lt 6;$i++){
    $on=@(Find-BlueSwitches $path)
    if(-not $on.Count){break}
    $y=$on[0];Click-PrivacyPoint 572 $y $owner
    Capture "$name-change-$i";$path=Join-Path $Evidence "$name-change-$i.png"
    $updated=@(Find-BlueSwitches $path)
    if($updated.Count -ge $on.Count){throw 'Visible blue switch count did not decrease'}
  }
  Capture "$name-selected";$selected=Join-Path $Evidence "$name-selected.png";$r=Read-PrivacyScreen $selected
  if($r.text -notmatch 'Choose privacy settings for your device' -or @(Find-BlueSwitches $selected).Count){throw 'Could not confirm visible blue switches cleared'}
  $action=@($r.words|Where-Object {$_.Text -cin @('Next','Accept')})
  # Instructions mention Accept too; select only text in the visible bottom action row.
  $action=@($action|Where-Object {$_.BoundingRect.Y -gt ([System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Height*0.75)})
  if($action.Count -ne 1){throw 'Could not identify the unique visible privacy action'}
  $b=$action[0].BoundingRect;$x=[int]($b.X+$b.Width/2);$y=[int]($b.Y+$b.Height/2)
  Click-PrivacyPoint $x $y $owner
  Write-Host "Normally clicked visible $($action[0].Text) after confirming screen and observed switch states"
}
function Complete-Privacy {
  $s=Snapshot '01-before'; Assert-Session $s
  $driver=@("${env:ProgramFiles(x86)}\Windows Application Driver\WinAppDriver.exe","$env:ProgramFiles\Windows Application Driver\WinAppDriver.exe") | Where-Object {Test-Path $_} | Select-Object -First 1
  @{driver=$driver;version=$(if($driver){(Get-Item $driver).VersionInfo.FileVersion});developerMode=(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense}|ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $Evidence 'driver.json')
  for ($page=1;$page -le 6;$page++) {
    $privacy=Privacy-Page $s
    if (-not $privacy) {
      if ($s.center.name -in @('WWAHost','UserOOBEBroker','CloudExperienceHostBroker','CloudExperienceHost')) {
        # Pre-installed driver: read the actual Root UI tree as a second source.
        if ($driver -and -not (Get-NetTCPConnection -LocalPort 4723 -State Listen -ErrorAction SilentlyContinue)) {
          $dp=Start-Process $driver -ArgumentList '127.0.0.1','4723' -WindowStyle Hidden -PassThru
          try {Start-Sleep -Seconds 3; $resp=Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:4723/session' -ContentType 'application/json' -Body '{"desiredCapabilities":{"app":"Root","platformName":"Windows","deviceName":"WindowsPC"}}' -TimeoutSec 8; $sid=$resp.sessionId;if(-not $sid){$sid=$resp.value.sessionId};if($sid){$xml=Invoke-RestMethod -Uri "http://127.0.0.1:4723/session/$sid/source" -TimeoutSec 8; $document=[xml]$xml.value; @($document.SelectNodes('//*[@Name]')|Where-Object {$_.Name -match 'Choose privacy settings|^Next$|^Accept$|^Yes$|^No$'}|ForEach-Object {@{name=$_.Name;class=$_.ClassName}})|ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $Evidence 'privacy-root-controls.json');Invoke-RestMethod -Method Delete -Uri "http://127.0.0.1:4723/session/$sid" -TimeoutSec 5|Out-Null}} catch {Write-Host "WinAppDriver Root read: $($_.Exception.Message)"} finally {if(-not $dp.HasExited){$dp.CloseMainWindow()|Out-Null; if(-not $dp.WaitForExit(2000)){Stop-Process -Id $dp.Id -ErrorAction SilentlyContinue}}}
        }
        Complete-PrivacyPageByScreen $s $page; Start-Sleep -Seconds 4; $s=Snapshot "privacy-$page-after"; continue
      }
      break
    }
    $privacy.items|ForEach-Object {Element-Info $_}|ConvertTo-Json -Depth 6|Set-Content -Encoding UTF8 (Join-Path $Evidence "privacy-$page.json")
    Capture "privacy-$page-before"
    $owner=Owner-Root ([IntPtr]$privacy.root.Current.NativeWindowHandle)
    if($owner -eq [IntPtr]::Zero){throw 'Privacy root has no normal window handle'}
    $toggles=@($privacy.items | Where-Object {$_.Current.IsEnabled -and -not $_.Current.IsOffscreen -and @($_.GetSupportedPatterns()|Where-Object {$_.Id -eq [System.Windows.Automation.TogglePattern]::Pattern.Id}).Count})
    if(-not $toggles.Count){Complete-PrivacyPageByScreen $s $page; Start-Sleep -Seconds 4; $s=Snapshot "privacy-$page-after"; continue}
    foreach ($e in $toggles) {
      $t=$e.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
      if($t.Current.ToggleState -eq [System.Windows.Automation.ToggleState]::On){Click-Visible $e $owner}
      if($t.Current.ToggleState -ne [System.Windows.Automation.ToggleState]::Off){throw 'Unable to confirm optional setting off'}
    }
    $buttons=@($privacy.items|Where-Object {$_.Current.Name -in @('Next','Accept') -and $_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -and $_.Current.IsEnabled -and -not $_.Current.IsOffscreen})
    if($buttons.Count -ne 1){throw 'Expected precisely one visible Next/Accept'}
    $name=$buttons[0].Current.Name; Click-Visible $buttons[0] $owner;Write-Host "Normally selected $name in the visible privacy wizard"
    Start-Sleep -Seconds 4; $s=Snapshot "privacy-$page-after"
  }
  Start-Sleep -Seconds 2; $s=Snapshot '02-after'; Assert-Session $s
  if(Privacy-Page $s){throw 'Privacy wizard still visible'}
  Complete-Transient $s

}
function Complete-Transient($s) {
  for($i=1;$i -le 8;$i++){
    $name=$s.foreground.name; $h=[IntPtr]$s.foreground.hwnd
    if($name -in @('SearchHost','StartMenuExperienceHost') -and $s.foreground.title -in @('Search','Start','搜索','开始')) {
      [DesktopReadyNative]::PressKey(0x1b)
      Start-Sleep -Seconds 1
    } elseif($name -in @('wsl','WindowsTerminal','OpenConsole') -and $s.foreground.title -match 'wsl\.exe') {
      Capture "wsl-prompt-$i";$r=Read-PrivacyScreen (Join-Path $Evidence "wsl-prompt-$i.png")
      if($r.text -match 'Windows Subsystem for Linux' -and $r.text -match 'cancel' -and (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -eq $h){[System.Windows.Forms.SendKeys]::SendWait('{ESC}');Start-Sleep -Seconds 1;if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -eq $h){[System.Windows.Forms.SendKeys]::SendWait('%{F4}');Start-Sleep -Seconds 1}}else{Start-Sleep -Seconds 3}
    } elseif($name -eq 'SystemPropertiesPerformance' -and $s.foreground.title -in @('System Properties','Performance Options')) {
      $dialog=[System.Windows.Automation.AutomationElement]::FromHandle($h)
      $cancel=@($dialog.FindAll($desc,$all)|Where-Object {$_.Current.Name -eq 'Cancel' -and $_.Current.IsEnabled -and -not $_.Current.IsOffscreen})
      if($cancel.Count -eq 1){Click-Visible $cancel[0] $h;Start-Sleep -Seconds 1}else{break}
    } else {break}
    $s=Snapshot "03-transient-$i"
  }
}
# The browser or the hosted runner's console may hide the entire helper.
# Find one visible taskbar button and use an ordinary hit-tested click.
# The caller must still re-check foreground ownership and controls.
function Select-HelperTaskbar([IntPtr]$handle,[string]$label) {
  if ((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -eq $handle) {return}
  $tray = $root.FindAll($scope,$all) | Where-Object { $_.Current.ClassName -eq 'Shell_TrayWnd' } | Select-Object -First 1
  if (!$tray) {return}
  $entries = @($tray.FindAll($desc,$all) | Where-Object {
    $_.Current.Name -match 'UseGoodAI' -and !$_.Current.IsOffscreen -and $_.Current.IsEnabled -and
    $_.Current.ControlType -in @([System.Windows.Automation.ControlType]::Button,[System.Windows.Automation.ControlType]::ListItem)
  })
  if ($entries.Count -ne 1) {return}
  $r = $entries[0].Current.BoundingRectangle
  $x = [int]($r.X+$r.Width/2); $y = [int]($r.Y+$r.Height/2)
  $hit = Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y))))
  if ($hit -eq [IntPtr]$tray.Current.NativeWindowHandle) {
    Capture "$label-before-taskbar"
    [DesktopReadyNative]::Click($x,$y)
    Start-Sleep -Milliseconds 700
  }
}
# Normal click on a visible titlebar activates an ordinary app, without forcing
# foreground ownership or changing OS focus policy.
function Activate-VisibleWindow([IntPtr]$h) {
  if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -eq $h){return}
  $r=New-Object DesktopReadyNative+Rect;[void][DesktopReadyNative]::GetWindowRect($h,[ref]$r)
  $y=$r.Top+15
  # The assistant can cover the middle of the wide Terminal title bar.
  # Use only a visible part of the same bar, away from caption buttons.
  foreach ($fraction in 0.5,0.75,0.25) {
    $x=[int]($r.Left+($r.Right-$r.Left)*$fraction)
    if ($fraction -ne 0.5 -and $r.Right-$r.Left -lt 760) {continue}
    if ((Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y))))) -ne $h) {continue}
    [DesktopReadyNative]::Click($x,$y);Start-Sleep -Milliseconds 500
    break
  }
  if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'Visible target did not receive ordinary activation'}
}
function Assert-VisibleTarget([IntPtr]$h,[string]$name,[scriptblock]$BeforeAttempt=$null) {
  # Recheck the actual frontmost and hit-tested window throughout the job;
  # a later WSL/Start notification cannot be accepted as product evidence.
  for($i=0;$i -lt 25;$i++){
    $fg=Describe ([DesktopReadyNative]::GetForegroundWindow())
    if($fg.name -in @('SearchHost','StartMenuExperienceHost','wsl','WindowsTerminal','OpenConsole','SystemPropertiesPerformance') -and $fg.hwnd -ne $h.ToInt64()) {Complete-Transient @{foreground=$fg}}
    if($BeforeAttempt){ & $BeforeAttempt }
    try {
      Activate-VisibleWindow $h
      $r=New-Object DesktopReadyNative+Rect;[void][DesktopReadyNative]::GetWindowRect($h,[ref]$r)
      $x=[int](($r.Left+$r.Right)/2);$y=[int](($r.Top+$r.Bottom)/2)
      if((Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y))))) -eq $h -and (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -eq $h){
        $proof=@{foreground=(Describe ([DesktopReadyNative]::GetForegroundWindow()));center=(Describe ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y)))));target=(Describe $h)}
        $proof|ConvertTo-Json -Depth 6|Set-Content -Encoding UTF8 (Join-Path $Evidence "$name-window.json");return
      }
    } catch {}
    Start-Sleep -Seconds 2
  }
  Capture "$name-obscured";throw "Actual target window not visibly foreground for $name"
}
# Read the visible terminal's text provider, never a prompt guessed from
# the process name. The legacy broken console scrolls the same prompt forever.
function Read-ConsoleText([IntPtr]$Window) {
  $panel = [System.Windows.Automation.AutomationElement]::FromHandle($Window)
  $text = ''
  foreach ($node in (@($panel) + @($panel.FindAll($desc,$all)))) {
    $pattern = $null
    if ($node.Current.IsOffscreen -or !$node.TryGetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern, [ref]$pattern)) {continue}
    $value = ($pattern.GetVisibleRanges() | ForEach-Object { $_.GetText(-1) }) -join ''
    $value = $value -replace '\s+', ''
    if ($value.Length -gt $text.Length) {$text = $value}
  }
  return $text
}
function Assert-ConsoleBody([IntPtr]$window) {
  # A floating dialog may cover the prompt while leaving the centre visible.
  # Check text rows across the visible client area, including the left edge.
  $rect=New-Object DesktopReadyNative+Rect
  if (![DesktopReadyNative]::GetWindowRect($window,[ref]$rect) -or
      (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $window) {throw 'Terminal is not in front'}
  $area=[System.Windows.Forms.Screen]::FromHandle($window).WorkingArea
  $bottom=[Math]::Min($rect.Bottom-12,$area.Bottom-1)
  $right=[Math]::Min($rect.Right-18,$area.Right-1)
  for ($y=$rect.Top+43; $y -lt $bottom; $y+=16) {
    for ($x=$rect.Left+17; $x -lt $right; $x+=52) {
      $point=[DesktopReadyNative+Point]::new($x,$y)
      if ((Owner-Root ([DesktopReadyNative]::WindowFromPoint($point))) -ne $window) {
        throw "Terminal text area obstructed at ($x,$y)"
      }
    }
  }
}
function Dismiss-QuickPicker([IntPtr]$Handle, [string]$Label) {
  # Only for tests of the pre-existing tools on the home screen. A repeated
  # start with the same missing tools may remember a dismissal.
  $until=(Get-Date).AddSeconds(40)
  $started=Get-Date
  $clicked=$false
  do {
    Start-Sleep -Milliseconds 350
    $panel=[System.Windows.Automation.AutomationElement]::FromHandle($Handle)
    $visible=@($panel.FindAll($desc,$all) | Where-Object {!$_.Current.IsOffscreen})
    $names=@($visible | ForEach-Object {([string]$_.Current.Name).Trim()})
    if ($names -contains '选择接入项目') {
      if ($clicked) {continue}
      # Both the title bar and the web dialog can have a Chinese Close
      # button. Escape dismisses only the open modal.
      Assert-VisibleTarget $Handle "$Label-picker"
      Capture "$Label-picker"
      if ((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $Handle) {
        throw 'Picker lost focus before dismissal'
      }
      [DesktopReadyNative]::PressKey(0x1b)
      $clicked=$true
    } elseif ($names -contains '手动粘贴 Key' -and $names -contains '一键接入' -and
        ($clicked -or ((Get-Date)-$started).TotalSeconds -gt 4)) {
      Assert-VisibleTarget $Handle "$Label-home"
      Capture "$Label-home"
      return
    }
  } until ((Get-Date) -gt $until)
  Capture "$Label-no-home"
  throw "Home screen unavailable after the quick picker ($Label)"
}
function Test-Probe {
  $token = '{0:D12}' -f (Get-Random -Minimum ([long]0) -Maximum ([long]1000000000000))
  $shortcut=Join-Path $Evidence 'desktop-probe.lnk'
  $w=New-Object -ComObject WScript.Shell
  $l=$w.CreateShortcut($shortcut)
  $l.TargetPath="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
  # The probe is a local test script. Scope its policy to this child.
  $l.Arguments='-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "'+$PSCommandPath+'" -ProbeChild -Evidence "'+$Evidence+'" -Nonce '+$token
  $l.Save()
  Start-Process explorer.exe -ArgumentList ('"'+$shortcut+'"')
  $title="UseGoodAI Desktop Probe $token";$p=$null
  for($i=0;$i -lt 30;$i++){Start-Sleep -Seconds 1;$p=Get-Process|Where-Object {$_.MainWindowTitle -eq $title}|Select-Object -First 1;if($p){break}}
  if(-not $p){throw 'Normal launcher did not open readiness probe'}
  try {
    if($p.SessionId -ne (Get-Process -Id $PID).SessionId){throw 'Probe opened in a different session'}
    $h=$p.MainWindowHandle;$win=[System.Windows.Automation.AutomationElement]::FromHandle($h)
    $s=Snapshot '04-probe-before';Assert-Session $s; Assert-VisibleTarget $h 'probe-button'
    $button=@($win.FindAll($desc,$all)|Where-Object {$_.Current.Name -eq 'Probe click'})|Select-Object -First 1
    if(-not $button){throw 'Probe button not readable'}
    Click-Visible $button $h
    $clicked=Get-Content (Join-Path $Evidence 'probe-result.json') -Raw|ConvertFrom-Json
    if(-not $clicked.clicked -or $clicked.pid -ne $p.Id -or $clicked.editCenter.Count -ne 2){throw 'Actual mouse event not confirmed'}
    # This is our own test form: the child reports its real edit control center.
    # Still require a matching OS hit before clicking and the focused control's
    # actual TextChanged event with the unique marker afterwards.
    Assert-VisibleTarget $h 'probe-edit'
    $x=[int]$clicked.editCenter[0];$y=[int]$clicked.editCenter[1]
    if((Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y))))) -ne $h -or (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'Probe edit is not in its actual visible foreground window'}
    [DesktopReadyNative]::Click($x,$y);Start-Sleep -Milliseconds 300
    if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'Probe lost foreground before input'}
    [DesktopReadyNative]::TypeDigits($token)
    Start-Sleep -Seconds 1
    $r=Get-Content (Join-Path $Evidence 'probe-result.json') -Raw|ConvertFrom-Json
    if(-not $r.clicked -or $r.text -cne $token -or $r.mouseXY.Count -ne 2 -or -not $r.editFocused){throw 'Actual mouse and keyboard events were not received'}
    Assert-VisibleTarget $h 'probe-result'
    $s=Snapshot '05-probe-after';if($s.foreground.pid -ne $p.Id){throw 'Probe lost foreground before evidence'}
    @{ready=$true;probe=$token;session=$p.SessionId;mouse=$r.mouseXY;textMatch=$true;foreground=$s.foreground.pid;executionPolicy=$r.executionPolicy}|ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $Evidence 'readiness.json')
    Write-Host 'Normal Explorer desktop probe received actual mouse and keyboard events'
  } finally {if(-not $p.HasExited){$p.CloseMainWindow()|Out-Null}}
}
if ($Library) {return}
try {Complete-Privacy; Test-Probe} catch {Capture 'failed';@{ready=$false;error=$_.Exception.Message}|ConvertTo-Json|Set-Content -Encoding UTF8 (Join-Path $Evidence 'readiness.json');throw}
