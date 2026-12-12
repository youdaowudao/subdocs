. "$PSScriptRoot/common.ps1"
Set-Location $quick
if ($variant -notin '0','1') { throw 'Unknown discovery case' }
try {
    Step '候选 EXE 与原生回归'
    $frozenExe=$env:QUICK_CONNECT_EXE
    $ErrorActionPreference = 'Stop'
    New-Item -ItemType Directory -Force "$env:RUNNER_TEMP/candidate","$env:RUNNER_TEMP/agy-evidence" | Out-Null
    python -X utf8 build.py "$env:RUNNER_TEMP/candidate/1.UseGoodAI中转快速接入助手.exe"
    Check-Exit 'Antigravity'
    Copy-Item tools/antigravity-windows-readme.txt "$env:RUNNER_TEMP/candidate/使用说明.txt"
    Step 'Windows 原生回归与候选资源检查'
    $families = @(@('Claude','AnthropicPBC.Claude') | ForEach-Object { Get-AppxPackage -Name $_ } | Select-Object -ExpandProperty PackageFamilyName -Unique)
    $env:CLAUDE_TEST_REGISTERED_FAMILIES = if ($families.Count) { $families -join ' ' } else { 'none' }
    $env:QUICK_CONNECT_EXE="$env:RUNNER_TEMP/candidate/1.UseGoodAI中转快速接入助手.exe"
    go test -count=1 -timeout=5m ./connect ./tools/resources
    Check-Exit 'Antigravity'
    Step '官方 Windows x64 CLI 1.5.18 配置与原生对话'
    $ErrorActionPreference = 'Stop'
    if ((Get-CimInstance Win32_OperatingSystem).ProductType -ne 1) { throw 'Windows Server is prohibited' }
    $cli = Join-Path $env:LOCALAPPDATA 'agy\bin\agy.exe'
    New-Item -ItemType Directory -Force (Split-Path $cli) | Out-Null
    curl.exe -fL --retry 3 -o $cli 'https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.18-6386224290725888/windows-x64/cli_windows_x64.exe'
    Check-Exit 'Antigravity'
    $sha = (Get-FileHash $cli -Algorithm SHA512).Hash.ToLowerInvariant()
    if ($sha -ne '53605db7013dfed51e8c416d51e0c17a3b5ad0750c13da5669954ba4a281318746be0cf8cde2b256cfdb4bfbdade4badad1a0503931f8458416184549afa06b6') { throw 'Official CLI checksum mismatch' }
    $sha | Out-File "$env:RUNNER_TEMP/agy-evidence/official-cli.sha512"
    Unblock-File $cli
    $env:AGY_TEST_CLI=$cli; $env:AGY_TEST_EVIDENCE="$env:RUNNER_TEMP/agy-evidence"
    & $cli --version | Tee-Object "$env:AGY_TEST_EVIDENCE/cli-version.txt"
    go test -count=1 -timeout=3m -run '^TestAntigravityCLI$' -v ./connect
    Check-Exit 'Antigravity'
    Step 'Windows x64 最新 App 与 CLI 普通系统入口验收'
    $ErrorActionPreference = 'Stop'
    Get-CimInstance Win32_OperatingSystem | Format-List Caption,Version,OSArchitecture,ProductType
    if ((Get-CimInstance Win32_OperatingSystem).ProductType -ne 1) { throw 'Windows Server is prohibited' }
    # Actual desktop readiness first; never count background UIA or an OOBE screenshot as a pass.
    powershell.exe -NoProfile -STA -File tools/windows_desktop_ready.ps1 -Evidence "$env:RUNNER_TEMP/agy-evidence/desktop-readiness"
    if ($LASTEXITCODE -ne 0) { throw 'Runner desktop not ready; actual App test unverified' }
    $installer = Join-Path $env:RUNNER_TEMP 'Antigravity-x64.exe'
    curl.exe -fL --retry 3 -o $installer 'https://storage.googleapis.com/antigravity-public/antigravity-hub/2.37.0-6712985268387840/windows-x64/Antigravity-x64.exe'
    Check-Exit 'Antigravity'
    Get-FileHash $installer | Format-List | Out-File "$env:RUNNER_TEMP/agy-evidence/official-package.sha256"
    $p=Start-Process $installer -ArgumentList '/S' -PassThru
    if (-not $p.WaitForExit(240000)) { throw 'Official installer did not complete' }
    if ($p.ExitCode -ne 0) { throw "Installer exit $($p.ExitCode)" }
    $app=@("$env:LOCALAPPDATA/Programs/Antigravity/Antigravity.exe","$env:ProgramFiles/Antigravity/Antigravity.exe","${env:ProgramFiles(x86)}/Antigravity/Antigravity.exe") | Where-Object {Test-Path $_} | Select-Object -First 1
    if (-not $app) { $app=Get-ChildItem "$env:LOCALAPPDATA/Programs" -Filter Antigravity.exe -Recurse -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName -First 1 }
    if (-not $app) {throw 'Official App not found after installation'}
    Get-Process Antigravity -ErrorAction SilentlyContinue | Stop-Process -ErrorAction SilentlyContinue
    $cli = Join-Path $env:LOCALAPPDATA 'agy\bin\agy.exe'
    New-Item -ItemType Directory -Force (Split-Path $cli) | Out-Null
    curl.exe -fL --retry 3 -o $cli 'https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.22-5241614164164608/windows-x64/cli_windows_x64.exe'
    Check-Exit 'Antigravity'
    if ((Get-FileHash $cli -Algorithm SHA512).Hash.ToLowerInvariant() -ne '635c1024383e3779f3590a0e4462bc9ff1585c2eec4d6090f60ae5652f3a3b72d176449fbb064ec303e8c5df8785f8c7296fa85744ec929af334075b55f9b824') { throw 'Official CLI checksum mismatch' }
    Unblock-File $cli
    & $cli --version | Tee-Object "$env:RUNNER_TEMP/agy-evidence/cli-latest-version.txt"
    (Get-Item $app).VersionInfo.FileVersion | Out-File "$env:RUNNER_TEMP/agy-evidence/app-version.txt"
    $env:AGY_TEST_APP=$app
    $env:AGY_TEST_CLI=$cli
    $env:AGY_TEST_EVIDENCE="$env:RUNNER_TEMP/agy-evidence"
    $env:AGY_TEST_INTERACT=(Resolve-Path tools/antigravity_ui_windows.ps1).Path
    $env:AUTO_CONNECT_DISCOVERY_TEST="$variant"
    go test -count=1 -timeout=8m -run '^TestAntigravityWindowsNormalEntry$' -v ./connect
    Check-Exit 'Antigravity'
    Step '候选 EXE 短输入保护和完整密钥断网写入后恢复'
    $ErrorActionPreference='Stop'
    $exe=$frozenExe
    @{release=(Get-FileHash $exe).Hash;built=(Get-FileHash $env:QUICK_CONNECT_EXE).Hash} |
        ConvertTo-Json | Set-Content -Encoding UTF8 "$env:RUNNER_TEMP/agy-evidence/hashes.json"
    $version = (Select-String -Path connect/product.go -Pattern 'Version\s+=\s+"([^"]+)"').Matches[0].Groups[1].Value
    if ((Get-Item $exe).VersionInfo.FileVersion -ne $version) {throw 'Wrong candidate version'}
    $names=@('AGY_LLM_GATEWAY_URL','AGY_LLM_GATEWAY_API_KEY','AGY_LLM_GATEWAY_WIRE_PROTOCOL','AGY_LLM_GATEWAY_MODELS')
    $before=@($names | ForEach-Object {[Environment]::GetEnvironmentVariable($_,'User')}) | ConvertTo-Json
    $inputFile=Join-Path $env:RUNNER_TEMP 'fake-key.txt'
    'short' | Set-Content -Encoding ascii $inputFile
    $evidence="$env:RUNNER_TEMP/agy-evidence"
    # A redirected GUI process can exit before Windows PowerShell acquires
    # its handle. Keep the handle from creation and record the actual exit.
    function Invoke-GatewayCheck([string]$action, [string]$label, [int[]]$expected) {
        $check = @'
import pathlib, subprocess, sys
program, action, source, prefix = sys.argv[1:]
data = pathlib.Path(source).read_bytes() if action == 'connect' else b''
result = subprocess.run([program, '--antigravity', action], input=data, capture_output=True, timeout=60)
pathlib.Path(prefix+'.txt').write_bytes(result.stdout)
pathlib.Path(prefix+'-error.txt').write_bytes(result.stderr)
pathlib.Path(prefix+'-exit.txt').write_text(str(result.returncode))
'@
        python -c $check $exe $action $inputFile "$evidence/$label"
        Check-Exit "Run $label"
        $code = [int](Get-Content -Raw "$evidence/$label-exit.txt")
        if ($code -notin $expected) {throw "Unexpected $label exit code $code"}
    }
    Invoke-GatewayCheck connect exact-command @(1)
    if (![IO.File]::ReadAllText("$evidence/exact-command.txt").Contains('配置没有改动')) {throw 'Missing short input warning'}
    $after=@($names | ForEach-Object {[Environment]::GetEnvironmentVariable($_,'User')}) | ConvertTo-Json
    if ($after -ne $before -or (Test-Path "$env:APPDATA/UseGoodAI/Antigravity/connection.json")) {throw 'Rejected key changed user configuration'}
    $env:HTTPS_PROXY='http://127.0.0.1:1'
    $env:NO_PROXY='localhost,127.0.0.1'
    'candidate-offline-test-key' | Set-Content -Encoding ascii $inputFile
    Invoke-GatewayCheck connect offline-command @(3)
    if ([Environment]::GetEnvironmentVariable($names[1],'User') -cne 'candidate-offline-test-key' -or [Environment]::GetEnvironmentVariable($names[0],'User') -ne 'https://api.usegoodai.com' -or [Environment]::GetEnvironmentVariable($names[3],'User')) {throw 'Candidate did not persist the offline gateway'}
    Invoke-GatewayCheck restore offline-restored @(0,3)
    $after=@($names | ForEach-Object {[Environment]::GetEnvironmentVariable($_,'User')}) | ConvertTo-Json
    if ($after -ne $before) {throw 'Offline gateway was not restored'}
} finally {
    Save-Evidence 'agy-evidence'
    Save-Evidence 'candidate' @('*.exe','使用说明.txt')
}
Finish-Suite
