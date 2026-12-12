param(
    [Parameter(Mandatory)][string]$Exe,
    [Parameter(Mandatory)][string]$ReportDir,
    [ValidateSet('10', '11')][string]$WindowsVersion = '11',
    [switch]$LayoutOnly,
    [switch]$ClaudeLayout
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class ChineseUIInput {
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern void keybd_event(byte key,byte scan,int flags,UIntPtr extra);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
    [DllImport("user32.dll")] public static extern void mouse_event(int flags,int x,int y,int data,UIntPtr extra);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd,int msg,IntPtr w,IntPtr l);
}
'@
$null = New-Item -ItemType Directory -Force $ReportDir
$os = Get-CimInstance Win32_OperatingSystem
if ($os.ProductType -ne 1 -or $os.Caption -notmatch ("Windows " + $WindowsVersion + '\b')) { throw 'This test requires the requested Windows desktop OS.' }
$exePath = (Resolve-Path -LiteralPath $Exe).Path
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$work = Join-Path $env:TEMP ('UseGoodAI中文化 UI 测试 ' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Force $work
$copy = Join-Path $work '接入助手.exe'
Copy-Item -LiteralPath $exePath -Destination $copy -Force
$report = [ordered]@{ os = $os.Caption; build = $os.BuildNumber; architecture = $env:PROCESSOR_ARCHITECTURE; powershell = $PSVersionTable.PSVersion.ToString(); exeSha256 = (Get-FileHash $copy).Hash; version = (Get-Item $copy).VersionInfo.ProductVersion; cases = @(); failures = @() }
$path = Join-Path $ReportDir 'report.json'
function Save-Report { $report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $path -Encoding UTF8 }
function Require($Condition, [string]$Message) { if (-not $Condition) { throw $Message } }
function Wait-Until([scriptblock]$Condition, [int]$Seconds) {
    $until = [DateTime]::UtcNow.AddSeconds($Seconds)
    do { $value = & $Condition; if ($value) { return $value }; Start-Sleep -Milliseconds 200 } while ([DateTime]::UtcNow -lt $until)
    throw 'Timed out waiting for the UI test condition.'
}
function Read-Record([string]$File) {
    if (-not $File -or -not (Test-Path -LiteralPath $File)) { return '' }
    $stream = New-Object IO.FileStream($File, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    $reader = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8, $true)
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}
function Save-Screen([string]$Name) {
    $bounds = [Windows.Forms.SystemInformation]::VirtualScreen
    $bitmap = New-Object Drawing.Bitmap($bounds.Width, $bounds.Height)
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    try { $graphics.CopyFromScreen($bounds.Location, [Drawing.Point]::Empty, $bounds.Size); $bitmap.Save((Join-Path $ReportDir ($Name + '.png'))) }
    finally { $graphics.Dispose(); $bitmap.Dispose() }
}
function Find-Text([string]$Text) {
    $condition = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty, $Text)
    return $window.FindFirst([Windows.Automation.TreeScope]::Descendants, $condition)
}
function Chinese-Button { Find-Text '一键中文化' }
function Worker {
    @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.ParentProcessId -eq $assistant.Id -and $_.CommandLine -match 'chinese-tool.*run\.ps1' })
}
function Console-Window {
    [Windows.Automation.AutomationElement]::RootElement.FindAll([Windows.Automation.TreeScope]::Children, [Windows.Automation.Condition]::TrueCondition) |
        Where-Object { $_.Current.Name -like '*UseGoodAI 一键中文化*' -and -not $_.Current.IsOffscreen } | Select-Object -First 1
}
function Focus-TestWindow([IntPtr]$Handle) {
    # Windows 11 opens Start at first logon. Dismiss it before foregrounding
    # the real target; otherwise a native click can land on the Start overlay.
    [ChineseUIInput]::keybd_event(27,0,0,[UIntPtr]::Zero)
    [ChineseUIInput]::keybd_event(27,0,2,[UIntPtr]::Zero)
    [ChineseUIInput]::SetThreadDpiAwarenessContext([IntPtr](-4)) | Out-Null
    $null = Wait-Until { [ChineseUIInput]::SetForegroundWindow($Handle) | Out-Null; [ChineseUIInput]::GetForegroundWindow() -eq $Handle } 30
    Start-Sleep -Milliseconds 300
}
function Check-FirstScreen([string]$Name, [string]$Expected) {
    $null = Wait-Until { Find-Text $Expected } 15
    Start-Sleep -Milliseconds 650
    $footer = Wait-Until { Find-Text '打开中转站网站' } 15
    $version = Wait-Until { Find-Text '检查更新' } 15
    Require (-not $version.Current.IsOffscreen -and $version.Current.BoundingRectangle.Bottom -le $window.Current.BoundingRectangle.Bottom) "Version link is clipped on ${Name}."
    $bounds = $footer.Current.BoundingRectangle
    Require (-not $footer.Current.IsOffscreen -and $bounds.Height -ge 30 -and $bounds.Bottom -le $window.Current.BoundingRectangle.Bottom) "Footer is clipped on ${Name}."
    $elements = $window.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
    foreach ($element in $elements) {
        $pattern = $null
        if ($element.TryGetCurrentPattern([Windows.Automation.ScrollPattern]::Pattern, [ref]$pattern)) {
            Require (-not $pattern.Current.VerticallyScrollable -and -not $pattern.Current.HorizontallyScrollable) "First screen scrolls on ${Name}."
        }
    }
    Assert-VisibleTarget $assistant.MainWindowHandle "first-screen-$Name"
    Save-Screen "first-screen-$Name"
    $report.firstScreens += $Name
}
function Click-Entry([string]$Name) {
    $entry = Wait-Until { Find-Text $Name } 15
    Assert-VisibleTarget $assistant.MainWindowHandle 'assistant-card-click'
    Click-Visible $entry $assistant.MainWindowHandle
}
function Check-Layout {
    Focus-TestWindow $assistant.MainWindowHandle
    $elements = $window.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
    foreach ($element in $elements) {
        $pattern = $null
        if ($element.TryGetCurrentPattern([Windows.Automation.ScrollPattern]::Pattern, [ref]$pattern)) {
            Require (-not $pattern.Current.HorizontallyScrollable) 'Long record path causes horizontal scrolling.'
        }
    }
    $report.layout = 'No horizontal scroll after the actual long record path.'
    Save-Screen 'layout-long-record'
    Save-Report
}
function Click-Chinese {
    $button = Wait-Until { Chinese-Button } 15
    Require $button.Current.IsEnabled 'Chinese button is disabled before a run.'
    Focus-TestWindow $assistant.MainWindowHandle
    Assert-VisibleTarget $assistant.MainWindowHandle 'chinese-button'
    Click-Visible $button $assistant.MainWindowHandle
}

# Reuse the existing desktop test's activation and download helpers only,
# without running its already-passed core matrix.
$coreTest = [IO.File]::ReadAllText((Join-Path $repo 'tests/codex-chinese-desktop.ps1'), [Text.Encoding]::UTF8)
$type = [regex]::Match($coreTest, "(?s)Add-Type -TypeDefinition @'\r?\n(.*?)\r?\n'@")
Add-Type -TypeDefinition $type.Groups[1].Value
$ast = [Management.Automation.Language.Parser]::ParseInput($coreTest, [ref]$null, [ref]$null)
foreach ($name in @('Get-CodexProcesses','Get-CodexMain','Start-Codex','Complete-PrivacyScreen')) {
    $function = $ast.FindAll({ param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $false) | Select-Object -First 1
    Invoke-Expression $function.Extent.Text
}
function Install-OfficialApp {
    if (-not (Get-AppxPackage -Name OpenAI.Codex)) {
        $architecture = 'x64'
        $packageFile = Join-Path $work 'ChatGPT.msix'
        $downloaded = $false
        foreach ($file in @("ChatGPT-$architecture.msix", 'ChatGPT.msix')) {
            & curl.exe -fsSL --connect-timeout 20 --max-time 400 ("https://persistent.oaistatic.com/codex-app-prod/"+$file) -o $packageFile
            if ($LASTEXITCODE -eq 0) { $downloaded = $true; break }
        }
        Require $downloaded 'Official ChatGPT package download did not complete.'
        $signature = Get-AuthenticodeSignature -LiteralPath $packageFile
        Require ($signature.Status -eq 'Valid') 'Official package signature is not valid.'
        Add-AppxPackage -Path $packageFile
        $report.packageSha256 = (Get-FileHash $packageFile).Hash
    }
    $package = Get-AppxPackage -Name OpenAI.Codex | Sort-Object Version -Descending | Select-Object -First 1
    [xml]$manifest = Get-Content -LiteralPath (Join-Path $package.InstallLocation 'AppxManifest.xml') -Raw
    $app = @($manifest.Package.Applications.Application) | Where-Object Id -EQ 'App' | Select-Object -First 1
    $script:codex = @{ Aumid = "$($package.PackageFamilyName)!App"; Exe = (Join-Path $package.InstallLocation $app.Executable.Replace('/','\')) }
    $report.chatgpt = @{ package = $package.PackageFullName; version = $package.Version.ToString(); minimumOS = [string]$manifest.Package.Dependencies.TargetDeviceFamily.MinVersion }
    Save-Report
}
function Run-Case([string]$Name, [bool]$Success, [bool]$CloseEarly = $false) {
    $before = @((Get-ChildItem -LiteralPath $logDir -Filter '中文化_*.txt' -ErrorAction SilentlyContinue).FullName)
    $script:stage = $Name + ': click'
    Write-Host $script:stage
    $watch = [Diagnostics.Stopwatch]::StartNew()
    Click-Chinese
    $worker = Wait-Until { Worker | Select-Object -First 1 } 20
    # A physical click must have launched the actual child first. Only
    # exercise double-submit prevention after proving the first input.
    $button = Chinese-Button
    Require ($button -and -not $button.Current.IsEnabled) 'Action was not disabled after launch.'
    try { $button.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() } catch { }
    $script:stage = $Name + ': visible console'
    $console = Wait-Until { Console-Window } 45
    $process = Get-Process -Id $worker.ProcessId
    $log = Wait-Until { Get-ChildItem -LiteralPath $logDir -Filter '中文化_*.txt' | Where-Object FullName -NotIn $before | Select-Object -First 1 } 15
    Require ((@(Worker)).Count -eq 1) 'Repeated clicking started more than one worker.'
    $running = Chinese-Button
    Require ($running -and -not $running.Current.IsEnabled) 'Chinese action must stay disabled while its console runs.'
    $script:stage = $Name + ': result'
    $firstCountdown = $null
    $end = [DateTime]::UtcNow.AddSeconds(190)
    do {
        $text = Read-Record $log.FullName
        if ($text -match '已完成，5 秒后自动关闭') { $firstCountdown = $watch.Elapsed.TotalSeconds; break }
        if (-not $Success -and $text -match '\[失败\]') { break }
        Start-Sleep -Milliseconds 200
    } until ($process.HasExited -or [DateTime]::UtcNow -gt $end)
    if (!$Success) {
        Require ($text -match '\[失败\]' -and $text -match '尚未安装官方 ChatGPT 桌面版') 'Expected missing-app failure was not shown.'
    }
    $consoleHandle = [IntPtr]$console.Current.NativeWindowHandle
    Assert-VisibleTarget $consoleHandle ($Name+'-console')
    Assert-ConsoleBody $consoleHandle
    $visibleText = Read-ConsoleText $consoleHandle
    Save-Screen ($Name+'-console')
    Assert-ConsoleBody $consoleHandle
    if ($Success) {
        Require ($visibleText -match '已完成，[1-5]秒后自动关闭') 'Countdown missing from visible terminal text.'
    } else {
        Require ($visibleText -match '尚未安装官方ChatGPT桌面版') 'Missing-app error not visible in terminal.'
    }
    if ($Success) {
        Require ($null -ne $firstCountdown -and -not $process.HasExited) 'Success did not leave a visible five-second countdown.'
        if ($CloseEarly) {
            [ChineseUIInput]::PostMessage([IntPtr]$console.Current.NativeWindowHandle, 16, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
        }
        Require ($process.WaitForExit(12000)) 'Successful console did not close.'
        $final = Read-Record $log.FullName
        if (-not $CloseEarly) {
            Require (($watch.Elapsed.TotalSeconds-$firstCountdown) -ge 4 -and ($watch.Elapsed.TotalSeconds-$firstCountdown) -lt 10) 'Countdown closure did not take about five seconds.'
            Require (([regex]::Matches($final, '已完成，[1-5] 秒后自动关闭')).Count -eq 5) 'Countdown record is incomplete.'
        }
        Require ($final -match '\[成功\]' -and $final -notmatch '\[失败\]') 'Actual operation failed.'
    } else {
        Start-Sleep -Seconds 7
        Require (-not $process.HasExited) 'Failure console closed automatically.'
        Require ((Read-Record $log.FullName) -notmatch '已完成，5 秒后') 'Failure was treated as success.'
        $script:stage = $Name + ': close retained console'
        $consoleHandle = [IntPtr]$console.Current.NativeWindowHandle
        Focus-TestWindow $consoleHandle
        # Native title-bar click focuses the target before sending Enter.
        # SendKeys immediately after SetForegroundWindow can hit the driver.
        $bounds = $console.Current.BoundingRectangle
        $x = [int]($bounds.X+$bounds.Width/2)
        $y = [int]($bounds.Y+12)
        $point = New-Object DesktopReadyNative+Point($x,$y)
        Require ((Owner-Root ([DesktopReadyNative]::WindowFromPoint($point))) -eq $consoleHandle) 'Console title obscured.'
        [ChineseUIInput]::SetCursorPos($x,$y) | Out-Null
        [ChineseUIInput]::mouse_event(2,0,0,0,[UIntPtr]::Zero)
        [ChineseUIInput]::mouse_event(4,0,0,0,[UIntPtr]::Zero)
        $null = Wait-Until { [ChineseUIInput]::GetForegroundWindow() -eq $consoleHandle } 5
        Start-Sleep -Milliseconds 300
        Assert-VisibleTarget $consoleHandle "$Name-close"
        [ChineseUIInput]::keybd_event(13,0,0,[UIntPtr]::Zero)
        [ChineseUIInput]::keybd_event(13,0,2,[UIntPtr]::Zero)
        Require ($process.WaitForExit(15000)) 'Failure console did not respond to Enter.'
    }
    $null = Wait-Until { $button = Chinese-Button; $button -and $button.Current.IsEnabled } 15
    if ($Success -and -not $CloseEarly) {
        $null = Wait-Until { Find-Text ("中文设置已完成，请自己重新打开 ChatGPT。运行记录："+$log.FullName) } 15
    }
    Require (-not $assistant.HasExited) 'Assistant closed with its PowerShell window.'
    if ($Success) {
        Require (-not (Get-CodexProcesses)) 'ChatGPT was left running after the button completed.'
        Require (-not (Get-NetTCPConnection -State Listen -LocalPort 9240 -ErrorAction SilentlyContinue)) 'Debug port was left listening.'
    }
    $destination = Join-Path $ReportDir ($Name+'.txt')
    Copy-Item -LiteralPath $log.FullName -Destination $destination
    $report.cases += @{ name = $Name; seconds = [Math]::Round($watch.Elapsed.TotalSeconds,2); expectedSuccess = $Success; workerExit = $process.ExitCode; visibleConsole = $true; record = (Split-Path $destination -Leaf); passed = $true }
    Save-Report
}

function Start-Assistant {
    Start-Process -FilePath $copy
    $script:assistant = Wait-Until { Get-Process | Where-Object { $_.Path -ieq $copy -and $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1 } 90
    $script:window = [Windows.Automation.AutomationElement]::FromHandle($assistant.MainWindowHandle)
}
function Install-ClaudeLayoutApp {
    if (Get-AppxPackage -Name Claude) { return }
    $installer = Join-Path $work 'Claude.msix'
    & curl.exe -fsSL --connect-timeout 20 --max-time 400 'https://claude.ai/api/desktop/win32/x64/msix/latest/redirect' -o $installer
    Require ($LASTEXITCODE -eq 0) 'Official Claude MSIX download failed.'
    Add-AppxPackage -Path $installer
    Require (Get-AppxPackage -Name Claude) 'Official Claude MSIX was not registered.'
}

$originalAccessibility = $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS
$originalUserProfile = $env:USERPROFILE
$originalHome = $env:CODEX_HOME
$originalLocalAppData = $env:LOCALAPPDATA
$assistant = $null
$logDir = Join-Path $env:LOCALAPPDATA 'UseGoodAI/QuickConnect/logs'
try {
    . "$PSScriptRoot/windows_desktop_ready.ps1" -Evidence $ReportDir -Library
    if ($LayoutOnly) {
        $env:USERPROFILE = Join-Path $work 'User'
        $env:CODEX_HOME = Join-Path $env:USERPROFILE '.codex'
        $env:LOCALAPPDATA = Join-Path $work 'Layout AppData'
        $null = New-Item -ItemType Directory -Force $env:CODEX_HOME,$env:LOCALAPPDATA
        $logDir = Join-Path $env:LOCALAPPDATA 'UseGoodAI/QuickConnect/logs'
    }
    if ($ClaudeLayout) { Install-ClaudeLayoutApp }
    $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = '--force-renderer-accessibility'
    Start-Assistant
    Dismiss-QuickPicker $assistant.MainWindowHandle 'chinese-first'
    $button = Wait-Until { Chinese-Button } 25
    $models = Find-Text '国产模型'
    Require ($models -and $button.Current.BoundingRectangle.Top -ge $models.Current.BoundingRectangle.Bottom) 'Chinese entry is not below the two tools.'
    Focus-TestWindow $assistant.MainWindowHandle
    $report.firstScreens = @()
    Check-FirstScreen 'codex' '一键中文化'
    Click-Entry 'Claude'
    $claudeTitle = if ($ClaudeLayout) { '一键接入' } else { '没检测到 Claude 桌面版' }
    Check-FirstScreen 'claude' $claudeTitle
    Click-Entry 'Antigravity'
    Check-FirstScreen 'antigravity' '恢复接入前设置'
    Click-Entry 'Codex'
    Click-Entry '生图工具'
    $apiKeys = Wait-Until { Find-Text '打开中转站 API 密钥页' } 15
    Require (-not $apiKeys.Current.IsOffscreen) 'Image setup does not show the API keys shortcut.'
    Check-FirstScreen 'image' '一键导入生图工具'
    Click-Entry '返回 Codex 接入'
    Click-Entry '国产模型'
    Check-FirstScreen 'models' '导入国产模型'
    Click-Entry '返回 Codex 接入'
    Save-Screen 'entry'
    if (-not (Get-AppxPackage -Name OpenAI.Codex)) { Run-Case 'missing-app' $false }
    Check-Layout
    if ($LayoutOnly) {
        $report.layoutOnly = $true
        Click-Entry '1020015031'
        Require ((Get-Clipboard -Raw) -eq '1020015031') 'Clicking the group number did not copy it.'
        $null = Wait-Until { Find-Text '已复制' } 3
        Save-Screen 'group-number-copied'
        $report.groupNumberCopied = $true
        $assistant.CloseMainWindow() | Out-Null
        Require ($assistant.WaitForExit(15000)) 'Assistant did not close before loading the connected profiles.'
        $fixture = Join-Path $repo 'usegoodai-codex-installer/quick-connect/connect/testdata'
        Copy-Item (Join-Path $fixture 'expected-config.toml') (Join-Path $env:CODEX_HOME 'config.toml')
        Copy-Item (Join-Path $fixture 'expected-auth.json') (Join-Path $env:CODEX_HOME 'auth.json')
        if ($ClaudeLayout) {
            # A synthetic saved profile exercises actual registered-app detection
            # and the exact release EXE. Claude itself is not launched.
            $profileId = '00000000-0000-4000-8000-00000000600d'
            $claude = Join-Path $env:LOCALAPPDATA 'Claude-3p'
            $claudeLibrary = Join-Path $claude 'configLibrary'
            $null = New-Item -ItemType Directory -Force $claudeLibrary
            '{"deploymentMode":"3p"}' | Set-Content -Encoding ascii (Join-Path $claude 'claude_desktop_config.json')
            @{appliedId=$profileId} | ConvertTo-Json | Set-Content -Encoding ascii (Join-Path $claudeLibrary '_meta.json')
            @{inferenceGatewayBaseUrl='https://api.usegoodai.com'; inferenceGatewayApiKey='sk-ui-layout-synthetic-fixture'; inferenceModels=@('claude-sonnet-5-5')} |
                ConvertTo-Json | Set-Content -Encoding ascii (Join-Path $claudeLibrary "$profileId.json")
        }
        Start-Assistant
        Focus-TestWindow $assistant.MainWindowHandle
        Dismiss-QuickPicker $assistant.MainWindowHandle 'chinese-next'
        Check-FirstScreen 'codex-connected' '已接入 UseGoodAI'
        Require (Find-Text '一键接入') 'Reconnection unavailable for Codex.'
        if ($ClaudeLayout) {
            Click-Entry 'Claude'
            Check-FirstScreen 'claude-connected' '已接入 UseGoodAI'
            Require (Find-Text '一键接入') 'Reconnection unavailable for Claude.'
        }
        return
    }
    Install-OfficialApp
    $null = Start-Codex
    Start-Sleep -Seconds 5
    Run-Case 'app-open' $true
    Run-Case 'repeat' $true
    Run-Case 'app-closed' $true
    Run-Case 'manual-console-close' $true $true
    $unpacked = Join-Path $env:LOCALAPPDATA 'UseGoodAI/QuickConnect/chinese-tool/chinese.ps1'
    Require ((Get-FileHash $unpacked).Hash -eq (Get-FileHash (Join-Path $repo 'docs/public/install/chinese.ps1')).Hash) 'Bundled core bytes changed.'
    Check-Layout
    Save-Screen 'finished'
} catch {
    $report.failedStage = $script:stage
    $report.failures += $_.Exception.Message
    Save-Screen 'failure'
    Get-ChildItem -LiteralPath $logDir -Filter '中文化_*.txt' -ErrorAction SilentlyContinue | Copy-Item -Destination $ReportDir -Force
    throw
} finally {
    $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = $originalAccessibility
    Save-Report
    if ($assistant -and -not $assistant.HasExited) { $assistant.CloseMainWindow() | Out-Null }
    $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = $originalAccessibility
    $env:USERPROFILE = $originalUserProfile
    $env:CODEX_HOME = $originalHome
    $env:LOCALAPPDATA = $originalLocalAppData
}
