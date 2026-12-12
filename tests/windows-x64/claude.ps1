. "$PSScriptRoot/common.ps1"
if ($variant -notmatch '^(website|store)-([01])$') { throw 'Invalid Claude configuration' }
$channel = $Matches[1]
$env:AUTO_CONNECT_DISCOVERY_TEST = $Matches[2]
Set-Location $quick
try {
    $version = (Select-String -Path connect/product.go -Pattern 'Version\s+=\s+"([^"]+)"').Matches[0].Groups[1].Value
    if ((Get-Item $exe).VersionInfo.FileVersion -ne $version) {
        Step 'Pre-package source candidate'
        $env:QUICK_CONNECT_EXE = "$temp/claude-candidate.exe"
        python -X utf8 build.py $env:QUICK_CONNECT_EXE
        Check-Exit 'Claude pre-package build'
    }
    Step 'Clean user and native Claude protocol'
    if (@(Get-AppxPackage Claude).Count -or @(Get-AppxPackage AnthropicPBC.Claude).Count) { throw 'Expected a clean user' }
    $env:CLAUDE_TEST_REGISTERED_FAMILIES = 'none'
    go test -count=1 -v -timeout=4m -run '^TestClaude(PowerShellCommand|ReleasePipeProtocol)$' .
    Check-Exit 'Claude clean profile'
    go test -count=1 -v -run '^TestClaudeNative' ./connect
    Check-Exit 'Claude native'
    Run-Script "$tools/windows_claude_desktop.ps1" -Channel $channel
    $proof = Get-Content "$temp/claude-desktop-test/report.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    if (!$proof.registered -or !$proof.initialWindow -or !$proof.releaseConfig -or !$proof.processClosed -or !$proof.reopened -or
        !$proof.modelRequest -or !$proof.visibleReply -or $proof.channel -ne $channel -or
        $proof.assistantHash -ne (Get-FileHash $env:QUICK_CONNECT_EXE).Hash) {throw 'Incomplete Claude evidence'}
} finally { Save-Evidence 'claude-desktop-test' @('*.json','*.txt','*.png','*.log','foreground') }
Finish-Suite
