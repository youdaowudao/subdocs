param([string]$Report, [string]$Version)
$ErrorActionPreference = 'Stop'
$config = Get-Content -Raw C:\OEM\test.json | ConvertFrom-Json
function Stage([string]$text) {
    $text | Set-Content -Encoding UTF8 "$Report/stage.txt"
}
Stage "Preparing Windows $Version x64 $($config.suite) $($config.variant)"
Add-Type -AssemblyName System.IO.Compression.FileSystem
$env:GITHUB_WORKSPACE = 'C:\ci'
$env:GITHUB_SHA = $config.sha
$env:RUNNER_OS = 'Windows'
$env:RUNNER_ARCH = 'X64'
$env:RUNNER_ENVIRONMENT = 'github-hosted'
$env:PYTHONUTF8 = '1'
# Go, Python, Node and the driver exchange UTF-8 even on a zh-CN console.
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$env:GOARCH = 'amd64'
$env:CGO_ENABLED = '0'
$env:PREVIEW_ORIGIN = $config.preview
$env:GITHUB_STEP_SUMMARY = "$env:RUNNER_TEMP\summary.md"
$env:X64_SUITE = $config.suite
$env:X64_VARIANT = $config.variant
$env:X64_VERSION = $Version
$env:X64_REPORT = $Report
[IO.Compression.ZipFile]::ExtractToDirectory('Z:\repo.zip', $env:GITHUB_WORKSPACE)
Set-Location $env:GITHUB_WORKSPACE
$env:QUICK_CONNECT_EXE = (Resolve-Path 'docs/public/download/usegoodai-quick-connect-windows-x64.exe').Path
$digest = (Get-FileHash -Algorithm SHA256 $env:QUICK_CONNECT_EXE).Hash.ToLowerInvariant()
if ($digest -cne $config.digest) { throw 'Unexpected Windows helper digest' }
foreach ($tool in @(Get-ChildItem Z:\tools -File -Filter '*.zip')) {
    Stage "Installing $($tool.BaseName)"
    $destination = "C:\tools\$($tool.BaseName)"
    [IO.Compression.ZipFile]::ExtractToDirectory($tool.FullName, $destination)
    switch ($tool.BaseName) {
        'go' { $destination += '\go\bin' }
        'node' { $destination = (Get-ChildItem -Directory $destination | Select-Object -First 1).FullName }
        'python' {
            # Discover the repository and Windows wheels like regular CPython.
            Rename-Item "$destination\python313._pth" 'python313._pth.orig'
            if (Test-Path 'Z:\tools\packages') {
                Copy-Item 'Z:\tools\packages' -Destination "$destination\packages" -Recurse
                $env:PYTHONPATH = "$destination\packages"
            }
        }
    }
    $env:Path = "$destination;$env:Path"
}
$driver = "tests\windows-x64\$($config.suite).ps1"
if (!(Test-Path -LiteralPath $driver -PathType Leaf)) { throw 'No matching x64 test' }
Stage "Running $($config.suite) $($config.variant)"
# Isolate scripts that use exit, change the environment, or register UIA types.
$log = "$env:RUNNER_TEMP\execution.log"
$env:X64_DONE = "$env:RUNNER_TEMP\suite.done"
# Toolchains write normal progress to stderr. Capture it without converting
# progress lines into terminating PowerShell errors, then check the exit code.
$ErrorActionPreference = 'Continue'
$code = -1
try {
    & powershell.exe -NoProfile -NonInteractive -STA -File $driver *> $log
    $code = $LASTEXITCODE
} finally { $ErrorActionPreference = 'Stop' }
# Only the tests' selected evidence may leave this disposable desktop.
Get-Content $log -Tail 150 | ForEach-Object {
    $_ -replace 'https?://\S+', '[URL]' -replace '(?i)(sk-|test-(codex|image)|Bearer )[\w-]{10,}', '[fixture]'
} | Set-Content "$Report/execution.log" -Encoding UTF8
if ($code -ne 0 -or !(Test-Path $env:X64_DONE)) {
    throw "Windows $Version $($config.suite) $($config.variant) exited $code without complete evidence. See execution.log"
}
Stage 'Completed'
@{passed=$true;phase='complete';suite=$config.suite;variant=$config.variant;sha=$env:GITHUB_SHA;digest=$digest} |
    ConvertTo-Json | Set-Content "$Report/completion.tmp" -Encoding UTF8
Move-Item "$Report/completion.tmp" "$Report/completion.json"
