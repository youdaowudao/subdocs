# Synthetic acceptance only. Ordinary desktop input; CDP supplies geometry only.
param([string]$Evidence,[string]$ExpectedRoot,[string]$Mode,[string]$Name,[double]$X,[double]$Y,[string]$TextFile)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
. "$repo/usegoodai-codex-installer/quick-connect/tools/windows_desktop_ready.ps1" -Evidence $Evidence -Library
$targets=@(Get-Process | Where-Object {$_.MainWindowHandle -ne 0 -and $_.ProcessName -eq 'Codex' -and $_.Path.StartsWith($ExpectedRoot,[StringComparison]::OrdinalIgnoreCase)})
if($targets.Count -ne 1){throw "Expected one actual official Codex window, found $($targets.Count)"}
$h=[IntPtr]$targets[0].MainWindowHandle
Assert-VisibleTarget $h $Name
if($Mode -eq 'capture'){Capture $Name;exit}
Add-Type @'
using System;using System.Runtime.InteropServices;
public class CodexInputGeometry {
 [StructLayout(LayoutKind.Sequential)] public struct Point {public int X,Y;}
 [StructLayout(LayoutKind.Sequential)] public struct Rect {public int L,T,R,B;}
 [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h,out Rect r);
 [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h,ref Point p);
}
'@
if($Mode -eq 'click') {
 if($X -lt 0 -or $X -gt 1 -or $Y -lt 0 -or $Y -gt 1){throw 'Invalid normalized control geometry'}
 $rect=New-Object CodexInputGeometry+Rect;$origin=New-Object CodexInputGeometry+Point
 if(-not [CodexInputGeometry]::GetClientRect($h,[ref]$rect) -or -not [CodexInputGeometry]::ClientToScreen($h,[ref]$origin)){throw 'No actual window geometry'}
 $px=[int]($origin.X+$X*($rect.R-$rect.L));$py=[int]($origin.Y+$Y*($rect.B-$rect.T))
 $hit=Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($px,$py))))
 if($hit -ne $h -or (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'Actual control is not in visible Codex foreground'}
 [DesktopReadyNative]::Click($px,$py)
} elseif($Mode -eq 'text') {
 if((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h){throw 'Codex lost foreground before input'}
 Set-Clipboard -Value ([IO.File]::ReadAllText($TextFile,[Text.Encoding]::UTF8))
 [System.Windows.Forms.SendKeys]::SendWait('^v')
} else {throw 'Unknown input operation'}
