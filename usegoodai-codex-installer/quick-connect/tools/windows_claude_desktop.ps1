param([Parameter(Mandatory=$true)][ValidateSet('website','store')][string]$Channel)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Use a disposable Windows desktop runner only.' }
$os = Get-CimInstance Win32_OperatingSystem
if ($os.ProductType -ne 1 -or $os.Caption -notmatch 'Windows (10|11)\b' -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Windows 10 or 11 x64 desktop required.' }
$work = Join-Path $env:RUNNER_TEMP 'claude-desktop-test'
New-Item -ItemType Directory -Force $work | Out-Null
$report = [ordered]@{ channel = $Channel; os = $os.Caption; build = $os.BuildNumber; architecture = $env:PROCESSOR_ARCHITECTURE; assistantHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $env:QUICK_CONNECT_EXE).Hash; registered = $false; initialWindow = $false; releaseConfig = $false; processClosed = $false; reopened = $false; startupGatewayRequest = $false; modelRequest = $false }
$package = $null
$gateway = $null
$oldGateway = $env:CLAUDE_TEST_LOCAL_GATEWAY

# Reuse the existing real Windows desktop harness's activation and initial
# privacy screen handling. This is runner setup, not part of Claude's login.
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$coreTest = [IO.File]::ReadAllText((Join-Path $repo 'tests/codex-chinese-desktop.ps1'), [Text.Encoding]::UTF8)
$type = [regex]::Match($coreTest, "(?s)Add-Type -TypeDefinition @'\r?\n(.*?)\r?\n'@")
Add-Type -TypeDefinition $type.Groups[1].Value
$ast = [Management.Automation.Language.Parser]::ParseInput($coreTest, [ref]$null, [ref]$null)
$privacy = $ast.FindAll({ param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Complete-PrivacyScreen' }, $false) | Select-Object -First 1
Invoke-Expression $privacy.Extent.Text

. (Join-Path $PSScriptRoot 'windows_desktop_ready.ps1') -Evidence (Join-Path $work 'foreground') -Library
function Save-Report { $report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $work 'report.json') -Encoding UTF8 }
function Desktop-Processes {
  if (-not $package) { return }
  Get-Process -Name Claude -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($package.InstallLocation + '\', [StringComparison]::OrdinalIgnoreCase) }
}
function Wait-Desktop {
  $deadline = (Get-Date).AddSeconds(90)
  do {
    $window = Desktop-Processes | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    if ($window) { return $window }
    Start-Sleep -Seconds 1
  } while ((Get-Date) -lt $deadline)
  throw 'No actual Claude desktop window appeared.'
}
function Open-Desktop {
  [uint32]$id = 0
  $hr = [CiDesktop]::Launch("$($package.PackageFamilyName)!$appId", '', [ref]$id)
  if ($hr -lt 0) { throw ('Activation failed 0x{0:X8}' -f $hr) }
  Wait-Desktop
}
function Record-Files([string]$Label) {
  $roots = @((Join-Path $env:LOCALAPPDATA 'Claude-3p'), (Join-Path $env:LOCALAPPDATA 'Claude'), (Join-Path $env:LOCALAPPDATA ('Packages\' + $package.PackageFamilyName + '\LocalCache')))
  $files = foreach ($root in $roots) { if (Test-Path -LiteralPath $root) { Get-ChildItem -LiteralPath $root -Filter claude_desktop_config.json -Recurse -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName } }
  $report[$Label] = @($files)
  Save-Report
}
function Run-Go([string[]]$testArgs) {
  & go @testArgs
  if ($LASTEXITCODE -ne 0) { throw "Go test failed: $LASTEXITCODE" }
}
function Find-WinGet {
  $command = Get-Command winget.exe -ErrorAction SilentlyContinue
  if ($command) { return $command.Source }
  $appInstaller = Get-AppxPackage -Name Microsoft.DesktopAppInstaller | Sort-Object Version -Descending | Select-Object -First 1
  if ($appInstaller) {
    $path = Join-Path $appInstaller.InstallLocation 'winget.exe'
    if (Test-Path -LiteralPath $path) { return $path }
  }
}
function Save-Window($Window, [string]$Label) {
  Complete-PrivacyScreen
  $shell = New-Object -ComObject WScript.Shell
  Start-Sleep -Seconds 2
  $Window.Refresh()
  if ($Window.HasExited -or $Window.MainWindowHandle -eq 0) {throw "Claude window closed before $Label"}
  [void][CiDesktop]::ShowWindowAsync($Window.MainWindowHandle,3)
  # A new Store install may leave a minimized window behind the runner
  # console. Use the taskbar for ordinary activation and verify hit testing.
  [void]$shell.AppActivate($Window.Id)
  Start-Sleep -Seconds 1
  if ((Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $Window.MainWindowHandle) {
    $taskbar = [System.Windows.Automation.AutomationElement]::RootElement.FindAll($scope,$all) | Where-Object {$_.Current.ClassName -eq 'Shell_TrayWnd'} | Select-Object -First 1
    if ($taskbar) {
      $task = $taskbar.FindAll($desc,$all) | Where-Object {$_.Current.Name -match '^Claude' -and -not $_.Current.IsOffscreen -and $_.Current.IsEnabled} | Select-Object -First 1
      if ($task) {
        $b=$task.Current.BoundingRectangle
        $x=[int]($b.X+$b.Width/2);$y=[int]($b.Y+$b.Height/2)
        $hit=Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y))))
        if ($hit -eq [IntPtr]$taskbar.Current.NativeWindowHandle) {
          [DesktopReadyNative]::Click($x,$y)
          Start-Sleep -Seconds 1
        }
      }
    }
  }
  $Window.Refresh()
  Assert-VisibleTarget $Window.MainWindowHandle $Label
  $screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $bitmap = New-Object System.Drawing.Bitmap($screen.Width, $screen.Height)
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  try {
    $graphics.CopyFromScreen($screen.Location, [System.Drawing.Point]::Empty, $screen.Size)
    $bitmap.Save((Join-Path $work ($Label + '.png')), [System.Drawing.Imaging.ImageFormat]::Png)
  } finally { $graphics.Dispose(); $bitmap.Dispose() }
  try {
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($Window.MainWindowHandle)
    $nodes = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    $names = foreach ($node in $nodes) { if (!$node.Current.IsOffscreen) { $node.Current.Name } }
    $names | Set-Content -LiteralPath (Join-Path $work ($Label + '-uia.txt')) -Encoding UTF8
  } catch { Write-Host "UI automation inspection unavailable: $($_.Exception.Message)" }
}

try {
  Complete-PrivacyScreen
  Save-Report
  if ($Channel -eq 'store') {
    $family = 'AnthropicPBC.Claude_fnn82j28hfe8t'
    $name = 'AnthropicPBC.Claude'
    # The preinstalled Win11 client failed Store certificate validation
    # (0x8A15005E). Install Microsoft's current stable client on the guest
    # with the same official bootstrap used on clean Windows 10 desktops.
    Write-Host 'Bootstrapping WinGet on the test runner.'
    Install-PackageProvider -Name NuGet -Force | Out-Null
    Install-Module -Name Microsoft.WinGet.Client -Force -Repository PSGallery | Out-Null
    # Only this interactive user runs the Store checks. AllUsers tried to
    # register an older bundled App Installer over a newer one on Win10.
    Repair-WinGetPackageManager -Latest | Out-Null
    $winget = Find-WinGet
    if (-not $winget) { throw 'WinGet is still unavailable after the official bootstrap.' }
    & $winget --version
    if ($LASTEXITCODE -ne 0) { throw 'WinGet is not executable for the test user.' }
    Write-Host 'Installing official Microsoft Store product 9P6K58THS811.'
    & $winget install --id 9P6K58THS811 --exact --source msstore --accept-package-agreements --accept-source-agreements --disable-interactivity
    if ($LASTEXITCODE -ne 0) { throw "Microsoft Store installation failed: $LASTEXITCODE" }
  } else {
    $family = 'Claude_pzs8sxrjxfjjc'
    $name = 'Claude'
    $installer = Join-Path $work 'Claude.msix'
    # Official Claude Desktop enterprise deployment link, x64.
    Write-Host 'Downloading the official x64 Claude MSIX.'
    & curl.exe -fsSL --retry 2 --connect-timeout 20 --max-time 400 'https://claude.ai/api/desktop/win32/x64/msix/latest/redirect' -o $installer
    if ($LASTEXITCODE -ne 0) { throw "Official Claude MSIX download failed: $LASTEXITCODE" }
    Add-AppxPackage -Path $installer
    Remove-Item -LiteralPath $installer
  }
  $package = Get-AppxPackage -Name $name | Where-Object { $_.PackageFamilyName -eq $family } | Sort-Object Version -Descending | Select-Object -First 1
  if (-not $package) { throw 'Official package was not registered for this user.' }
  if ([string]$package.Architecture -ne 'X64') {throw 'Expected a native x64 desktop package'}
  $env:CLAUDE_TEST_REGISTERED_FAMILIES = $package.PackageFamilyName
  $report.registered = $true
  Write-Host "Registered package: $($package.PackageFamilyName) $($package.Version)"
  $report.package = $package | Select-Object Name, PackageFamilyName, PackageFullName, Version, InstallLocation, Publisher
  $manifest = Get-AppxPackageManifest -Package $package.PackageFullName
  $appId = @($manifest.Package.Applications.Application)[0].Id
  if (-not $appId) { throw 'Cannot locate the real desktop activation entry.' }
  Record-Files 'beforeFirstOpen'
  Run-Go @('test','-count=1','-v','-run','^TestClaudeNative','./connect')
  Run-Go @('test','-count=1','-v','-timeout=4m','-run','^TestClaudeReleaseWritesBothConfigurations$','.')
  $report.releaseConfig = $true
  $window = Open-Desktop
  Record-Files 'afterFirstOpen'
  Save-Window $window 'initial'
  $report.initialWindow = $true

  # Use the actual current-user config only in this disposable runner; the
  # candidate's key checks go to the existing mock, then the app goes to loopback.
  $port = 19473
  $gatewayLog = Join-Path $work 'gateway.log'
  $gateway = Start-Process python -ArgumentList @('-u','tools/claude_gateway_fixture.py',"$port") -RedirectStandardOutput $gatewayLog -RedirectStandardError (Join-Path $work 'gateway-error.log') -PassThru -WindowStyle Hidden
  Start-Sleep -Seconds 2
  if ($gateway.HasExited) { throw 'Local mock gateway failed to start.' }
  $env:CLAUDE_TEST_LOCAL_GATEWAY = "http://127.0.0.1:$port"
  Run-Go @('test','-count=1','-v','-timeout=4m','-run','^TestClaudeReleaseActualDesktopProfile$','.')
  $report.actualProfile = $true
  if (@(Desktop-Processes).Count) { throw 'The real Claude desktop process was not closed by the candidate.' }
  $report.processClosed = $true
  $window = Open-Desktop
  $report.reopened = $true
  Record-Files 'afterReconnect'
  Save-Window $window 'reopened'
  if ((Test-Path -LiteralPath $gatewayLog) -and (Select-String -LiteralPath $gatewayLog -Pattern 'received local /v1/messages' -Quiet)) { $report.startupGatewayRequest = $true }

  # Attempt a real new chat using the focused Claude window, never typing into
  # another application. The local endpoint records whether it got a message.
  Complete-PrivacyScreen
  [void][CiDesktop]::ShowWindowAsync($window.MainWindowHandle, 3)
  [uint32]$foregroundPid = 0
  $deadline = (Get-Date).AddSeconds(30)
  do {
    [void][CiDesktop]::SetForegroundWindow($window.MainWindowHandle)
    [void][CiDesktop]::GetWindowThreadProcessId([CiDesktop]::GetForegroundWindow(), [ref]$foregroundPid)
    if ($foregroundPid -eq $window.Id) { break }
    Start-Sleep -Milliseconds 300
  } while ((Get-Date) -lt $deadline)
  if ($foregroundPid -ne $window.Id) { throw 'Claude did not become the foreground window.' }
  [System.Windows.Forms.SendKeys]::SendWait('^n')
  Start-Sleep -Seconds 2
  [void][CiDesktop]::GetWindowThreadProcessId([CiDesktop]::GetForegroundWindow(), [ref]$foregroundPid)
  if ($foregroundPid -ne $window.Id) { throw 'Claude lost foreground focus.' }
  $editor = [Windows.Automation.AutomationElement]::FromHandle($window.MainWindowHandle).FindAll($desc,$all) |
    Where-Object { !$_.Current.IsOffscreen -and $_.Current.Name -eq 'Write your prompt to Claude' } | Select-Object -First 1
  if ($editor) {Click-Visible $editor $window.MainWindowHandle}
  Paste-Fixture $window.MainWindowHandle 'test-usg-desktop'
  Capture 'draft'
  [DesktopReadyNative]::PressKey(0x0d)
  $deadline = (Get-Date).AddSeconds(45)
  do {
    if ((Test-Path -LiteralPath $gatewayLog) -and (Select-String -LiteralPath $gatewayLog -Pattern 'received desktop test conversation' -Quiet)) { $report.modelRequest = $true; break }
    Start-Sleep -Seconds 1
  } while ((Get-Date) -lt $deadline)
  $deadline = (Get-Date).AddSeconds(25)
  do {
    Save-Window $window 'new-chat'
    $uiText = Get-Content -LiteralPath (Join-Path $work 'new-chat-uia.txt') -Raw -Encoding UTF8
    $report.visibleReply = [bool]($uiText -match 'Test OK')
    if ($report.visibleReply) {break}
    Start-Sleep -Seconds 1
  } while ((Get-Date) -lt $deadline)
  if (!$report.visibleReply) {throw 'No visible reply in Claude conversation'}
  if ($env:AUTO_CONNECT_DISCOVERY_TEST -eq '1') {
    $report.discovery = [bool](Select-String -LiteralPath $gatewayLog -Pattern 'discovery GET /v1/models' -Quiet)
    if (-not $report.discovery) { throw 'Claude never fetched /v1/models' }
    if ($uiText -notmatch 'Sonnet 4\.6') {throw 'Cannot confirm both model selector and reply in the actual conversation'}
  }
  if (-not $report.modelRequest) { throw 'A real new conversation with the local gateway could not be verified.' }
} catch {
  $report.error = $_.Exception.Message
  throw
} finally {
  Save-Report
  $env:CLAUDE_TEST_LOCAL_GATEWAY = $oldGateway
  Desktop-Processes | Stop-Process -Force -ErrorAction SilentlyContinue
  if ($gateway -and -not $gateway.HasExited) { Stop-Process -Id $gateway.Id -Force -ErrorAction SilentlyContinue }
  $installer = Join-Path $work 'Claude.msix'
  if (Test-Path -LiteralPath $installer) { Remove-Item -LiteralPath $installer -Force }
}
