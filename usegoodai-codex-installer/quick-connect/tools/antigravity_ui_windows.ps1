$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class AGYWindow {
  [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr w);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr w, out Rect r);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags,uint dx,uint dy,uint data,UIntPtr extra);
}
"@
function Capture([string]$name) {
  try {
    $bounds=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp=New-Object System.Drawing.Bitmap($bounds.Width,$bounds.Height)
    $g=[System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($bounds.X,$bounds.Y,0,0,$bmp.Size)
    $bmp.Save((Join-Path $env:AGY_TEST_EVIDENCE $name))
    $g.Dispose(); $bmp.Dispose()
  } catch { Write-Host "Screenshot unavailable: $($_.Exception.Message)" }
}
# Hosted Windows 11 can present its genuine first-sign-in privacy wizard
# over an otherwise running App. Finish it through the normal visible UI,
# declining optional sharing on this disposable test account. Never change
# OOBE registry flags, kill the wizard, or bypass an authorization prompt.
function Complete-RunnerPrivacyWizard {
  if ($env:GITHUB_ACTIONS -ne 'true') {return}
  Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes
  $element=[System.Windows.Automation.AutomationElement]
  $scope=[System.Windows.Automation.TreeScope]::Descendants
  $all=[System.Windows.Automation.Condition]::TrueCondition
  $seen=$false
  for ($page=1; $page -le 4; $page++) {
    $foreground=[AGYWindow]::GetForegroundWindow()
    if ($foreground -eq [IntPtr]::Zero) {return}
    $root=$element::FromHandle($foreground)
    $nodes=@($root.FindAll($scope,$all))
    $title='Choose privacy settings for your device'
    if ($root.Current.Name -ne $title -and -not @($nodes | Where-Object {$_.Current.Name -eq $title}).Count) {
      if ($seen) {Capture 'privacy-completed.png'}
      return
    }
    $seen=$true
    Capture "privacy-page-$page.png"
    $toggles=@($nodes | Where-Object {$_.Current.IsEnabled -and ($_.GetSupportedPatterns() | Where-Object {$_.Id -eq [System.Windows.Automation.TogglePattern]::Pattern.Id})})
    if (-not $toggles.Count) {throw 'Privacy wizard is visible but optional preferences are not exposed to UI Automation'}
    foreach ($control in $toggles) {
      $toggle=$control.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
      if ($toggle.Current.ToggleState -eq [System.Windows.Automation.ToggleState]::On) {$toggle.Toggle()}
      if ($toggle.Current.ToggleState -ne [System.Windows.Automation.ToggleState]::Off) {throw 'Could not decline optional sharing in the actual privacy wizard'}
    }
    $button=@($nodes | Where-Object {$_.Current.IsEnabled -and $_.Current.Name -in @('Next','Accept') -and $_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button}) | Select-Object -First 1
    if (-not $button) {throw 'Privacy wizard Next/Accept button is not accessible'}
    $name=$button.Current.Name
    $button.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Write-Host "Completed visible runner privacy page via $name with optional sharing off"
    Start-Sleep -Seconds 4
    if ($name -eq 'Accept') {Capture 'privacy-completed.png';return}
  }
  throw 'Privacy wizard could not be completed by normal UI'
}
$window=$null
for ($i=0; $i -lt 90; $i++) {
  $window=Get-Process -Name Antigravity -ErrorAction SilentlyContinue | Where-Object {$_.MainWindowHandle -ne 0} | Select-Object -First 1
  if ($window) {break}; Start-Sleep -Seconds 1
}
if (-not $window) {throw 'No actual Antigravity window in runner session'}
Start-Sleep -Seconds 6
Capture 'before.png'
Complete-RunnerPrivacyWizard
$h=$window.MainWindowHandle
$shell=New-Object -ComObject WScript.Shell
[void]$shell.AppActivate($window.Id)
[void][AGYWindow]::SetForegroundWindow($h)
Start-Sleep -Milliseconds 300
if ([AGYWindow]::GetForegroundWindow() -ne $h) {throw 'Runner did not allow actual foreground window activation'}
$r=New-Object AGYWindow+Rect
if (-not [AGYWindow]::GetWindowRect($h,[ref]$r)){throw 'Unable to read window rectangle'}
[void][AGYWindow]::SetCursorPos([int]($r.Left+($r.Right-$r.Left)*0.55),[int]($r.Bottom-90))
[AGYWindow]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
[AGYWindow]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
[System.Windows.Forms.SendKeys]::SendWait('test{ENTER}')
Start-Sleep -Seconds 8
Capture 'after.png'
[System.Windows.Forms.SendKeys]::SendWait('%{F4}')
