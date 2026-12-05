# Synthetic acceptance only. Ordinary desktop input; CDP supplies geometry only.
param([string]$Evidence,[string]$ExpectedExecutable,[string]$Mode,[string]$Name,[double]$X,[double]$Y,[string]$TextFile,[switch]$Serve)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
. "$repo/usegoodai-codex-installer/quick-connect/tools/windows_desktop_ready.ps1" -Evidence $Evidence -Library
Add-Type @'
using System;using System.Runtime.InteropServices;
public class CodexInputGeometry {
 [StructLayout(LayoutKind.Sequential)] public struct Point {public int X,Y;}
 [StructLayout(LayoutKind.Sequential)] public struct Rect {public int L,T,R,B;}
 [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h,out Rect r);
 [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h,ref Point p);
}
'@
function Invoke-CodexInput([string]$Mode,[string]$Name,[double]$X,[double]$Y,[string]$TextFile) {
$targets=@([DesktopReadyNative]::Windows() | Where-Object {
 $w=[IntPtr]$_;$owner=Get-Process -Id ([DesktopReadyNative]::Owner($w)) -ErrorAction SilentlyContinue
 $owner -and $owner.Path -eq $ExpectedExecutable -and -not [DesktopReadyNative]::Cloaked($w)
})
$foreground=Owner-Root ([DesktopReadyNative]::GetForegroundWindow())
if($targets -contains $foreground.ToInt64()){$h=$foreground}
elseif($targets.Count -eq 1){$h=[IntPtr]$targets[0]}
else{Snapshot "$Name-ambiguous"|Out-Null;throw "Cannot identify one actual official Codex window, found $($targets.Count)"}
try {Assert-VisibleTarget $h $Name} catch {Snapshot "$Name-failed"|Out-Null;throw}
Capture "$Name-before"
if($Mode -eq 'capture'){Capture $Name;return}
if($Mode -eq 'click') {
 if($X -lt 0 -or $X -gt 1 -or $Y -lt 0 -or $Y -gt 1){throw 'Invalid normalized control geometry'}
 $rect=New-Object CodexInputGeometry+Rect;$origin=New-Object CodexInputGeometry+Point
 if(-not [CodexInputGeometry]::GetClientRect($h,[ref]$rect) -or -not [CodexInputGeometry]::ClientToScreen($h,[ref]$origin)){throw 'No actual window geometry'}
 $px=[int]($origin.X+$X*($rect.R-$rect.L));$py=[int]($origin.Y+$Y*($rect.B-$rect.T))
 $hit=Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($px,$py))))
 if($hit -ne $h -or (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){Snapshot "$Name-control-obscured"|Out-Null;throw 'Actual control is not in visible Codex foreground'}
 [DesktopReadyNative]::Click($px,$py)
} elseif($Mode -eq 'text') {
 if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'Codex lost foreground before input'}
 Set-Clipboard -Value ([IO.File]::ReadAllText($TextFile,[Text.Encoding]::UTF8))
 [System.Windows.Forms.SendKeys]::SendWait('^v')
} elseif($Mode -eq 'escape') {
 if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'Codex lost foreground before Escape'}
 [System.Windows.Forms.SendKeys]::SendWait('{ESC}')
} else {throw 'Unknown input operation'}
Capture "$Name-after"
}
if($Serve) {
 [Console]::InputEncoding=New-Object Text.UTF8Encoding($false)
 [Console]::OutputEncoding=New-Object Text.UTF8Encoding($false)
 Write-Output '{"codex_input_ready":true}'
 while($null -ne ($line=[Console]::ReadLine())) {
  try {
   $request=$line|ConvertFrom-Json
   Invoke-CodexInput -Mode $request.mode -Name $request.name -X $request.x -Y $request.y -TextFile $request.text_file
   @{codex_input_result=$true;ok=$true;name=$request.name}|ConvertTo-Json -Compress|Write-Output
  } catch {
   @{codex_input_result=$true;ok=$false;name=$request.name;error=$_.Exception.Message}|ConvertTo-Json -Compress|Write-Output
  }
 }
} else {Invoke-CodexInput -Mode $Mode -Name $Name -X $X -Y $Y -TextFile $TextFile}
