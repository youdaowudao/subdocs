$ErrorActionPreference = 'Stop'
$quick = Join-Path $env:GITHUB_WORKSPACE 'usegoodai-codex-installer\quick-connect'
$tools = Join-Path $quick 'tools'
$temp = $env:RUNNER_TEMP
$exe = $env:QUICK_CONNECT_EXE
$variant = $env:X64_VARIANT
$reportDir = $env:X64_REPORT

function Step([string]$text) {
    Write-Host $text
    $text | Set-Content "$env:X64_REPORT\stage.txt" -Encoding UTF8
}
function Check-Exit([string]$name) {
    if ($LASTEXITCODE -ne 0) { throw "$name failed with exit code $LASTEXITCODE" }
}
function Run-Script([string]$file) {
    Step (Split-Path $file -Leaf)
    & powershell.exe -NoProfile -NonInteractive -STA -File $file @args
    Check-Exit $file
}
function Save-Evidence([string]$folder, [string[]]$files = @('*')) {
    $source = Join-Path $env:RUNNER_TEMP $folder
    if (!(Test-Path $source)) { return }
    $dest = Join-Path $env:X64_REPORT $folder
    $null = New-Item -Type Directory -Force -Path $dest
    foreach ($pattern in $files) {
        Get-ChildItem -Path (Join-Path $source $pattern) -ErrorAction SilentlyContinue |
            Copy-Item -Destination $dest -Recurse -Force
    }
}
function Finish-Suite {
    Set-Content -Path $env:X64_DONE -Value $env:X64_SUITE
}
