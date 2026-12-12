. "$PSScriptRoot/common.ps1"
try {
    Set-Location $quick
    Step 'Build an isolated loopback fixture from the branch'
    if ((Get-CimInstance Win32_OperatingSystem).ProductType -ne 1) { throw 'Windows Desktop only' }
    python -c "import build; build.bundle_image_tool('windows-amd64.exe'); build.bundle_models_script()"
    Check-Exit 'Antigravity entrypoint fixture'
    go build -tags desktop,production,wv2runtime.browser -ldflags '-H windowsgui -X main.serviceBaseURL=http://127.0.0.1:19481' -o "$env:RUNNER_TEMP/antigravity-entrypoints.exe" .
    Check-Exit 'Antigravity entrypoint fixture'
    $cli=Join-Path $env:LOCALAPPDATA 'agy/bin/agy.exe'
    New-Item -ItemType Directory -Force (Split-Path $cli)|Out-Null
    curl.exe -fL --retry 3 -o $cli 'https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.22-5241614164164608/windows-x64/cli_windows_x64.exe'
    Check-Exit 'Antigravity entrypoint fixture'
    if ((Get-FileHash $cli -Algorithm SHA512).Hash.ToLowerInvariant() -ne '635c1024383e3779f3590a0e4462bc9ff1585c2eec4d6090f60ae5652f3a3b72d176449fbb064ec303e8c5df8785f8c7296fa85744ec929af334075b55f9b824') { throw 'Official CLI checksum mismatch' }
    Unblock-File $cli
    & $cli --version
    Check-Exit 'Official CLI'
    Set-Location $env:GITHUB_WORKSPACE
    Run-Script "$env:GITHUB_WORKSPACE/tests/antigravity-entrypoints-windows.ps1" -Exe "$temp/antigravity-entrypoints.exe" -Evidence "$temp/entrypoints-evidence"
    $proof = Get-Content "$temp/entrypoints-evidence/result.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    if (!$proof.passed -or !$proof.ui -or !$proof.webProtocol -or !$proof.command) {throw 'Incomplete Antigravity entrypoint evidence'}
} finally { Save-Evidence 'entrypoints-evidence' }
Finish-Suite
