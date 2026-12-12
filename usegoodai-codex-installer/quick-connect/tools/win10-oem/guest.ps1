$ErrorActionPreference = 'Stop'
$windowsVersion = ([IO.File]::ReadAllText('C:\OEM\windows-version.txt')).Trim()
$share = 'Z:\'
for ($attempt = 0; $attempt -lt 90 -and -not (Test-Path $share); $attempt++) {
    if ($attempt -eq 15) { & net.exe use Z: '\\host.lan\Data' /persistent:no | Out-Null }
    Start-Sleep -Seconds 2
}
if (-not (Test-Path $share)) { throw 'Win10 shared report drive is unavailable.' }
$out = Join-Path $share 'report'
$null = New-Item -ItemType Directory -Force $out
$phase = 'environment'
try {
    $os = Get-CimInstance Win32_OperatingSystem
    $environment = @{ caption = $os.Caption; build = $os.BuildNumber; productType = $os.ProductType; architecture = $env:PROCESSOR_ARCHITECTURE; user = $env:USERNAME; session = (Get-Process -Id $PID).SessionId; admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }
    Add-Type -AssemblyName System.Windows.Forms
    $environment.screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.ToString()
    $environment.shell = $PSVersionTable.PSVersion.ToString()
    $environment.cpuArchitecture = (Get-CimInstance Win32_Processor | Select-Object -First 1).Architecture
    $environment.os64 = [Environment]::Is64BitOperatingSystem
    $environment.process64 = [Environment]::Is64BitProcess
    $graphics = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    try { $environment.dpi = $graphics.DpiX } finally { $graphics.Dispose() }
    $environment | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $out 'environment.json') -Encoding UTF8
    if (!$environment.os64 -or !$environment.process64 -or $environment.cpuArchitecture -ne 9 -or $environment.architecture -ne 'AMD64' -or $os.ProductType -ne 1 -or $os.Caption -notmatch ('Windows '+$windowsVersion+'\b') -or $environment.session -eq 0) { throw 'The requested interactive Windows x64 desktop is required.' }
    $env:RUNNER_TEMP = 'C:\ci-temp'
    $null = New-Item -ItemType Directory -Force $env:RUNNER_TEMP
    $webview = Join-Path $env:TEMP 'MicrosoftEdgeWebview2Setup.exe'
    & curl.exe -fsSL --connect-timeout 20 --max-time 180 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' -o $webview
    if ($LASTEXITCODE -ne 0) { throw 'Official WebView2 bootstrapper download failed.' }
    $setup = Start-Process -FilePath $webview -ArgumentList '/silent /install' -Wait -PassThru
    if ($setup.ExitCode -ne 0) { throw "WebView2 setup failed: $($setup.ExitCode)" }
    $phase = 'desktop-readiness'
    $env:GITHUB_ACTIONS = 'true'
    $logonDeadline = [DateTime]::UtcNow.AddMinutes(3)
    while (Get-Process -Name FirstLogonAnim -ErrorAction SilentlyContinue | Where-Object SessionId -eq $environment.session) {
        if ([DateTime]::UtcNow -ge $logonDeadline) { throw 'Windows first sign-in animation did not finish.' }
        Start-Sleep -Seconds 2
    }
    # Explorer launches the probe from the local desktop, while the share
    # is used only to export the completed evidence to the host runner.
    $readiness = Join-Path $env:RUNNER_TEMP 'desktop-readiness'
    try {
        & 'C:\OEM\repo\usegoodai-codex-installer\quick-connect\tools\windows_desktop_ready.ps1' -Evidence $readiness
    } finally {
        if (Test-Path -LiteralPath $readiness) {
            Copy-Item -LiteralPath $readiness -Destination $out -Recurse -Force
        }
    }
    if (Test-Path 'C:\OEM\test.json') {
        $phase = 'x64-suite'
        & 'C:\OEM\run.ps1' -Report $out -Version $windowsVersion
        return
    }
    $phase = 'ui'
    $testOptions = @{ Exe = 'C:\OEM\candidate.exe'; ReportDir = $out; WindowsVersion = $windowsVersion }
    if (Test-Path 'C:\OEM\layout-only.txt') { $testOptions.LayoutOnly = $true }
    & 'C:\OEM\repo\usegoodai-codex-installer\quick-connect\tools\windows_chinese_ui.ps1' @testOptions
    @{ passed = $true; phase = 'complete' } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $out 'completion.json') -Encoding UTF8
} catch {
    @{ passed = $false; phase = $phase; error = $_.Exception.Message } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $out 'completion.json') -Encoding UTF8
}
