. "$PSScriptRoot/common.ps1"
try {
    $env:CLAUDE_TEST_REGISTERED_FAMILIES = 'none'
    if (@(Get-AppxPackage Claude).Count -or @(Get-AppxPackage AnthropicPBC.Claude).Count) { throw 'Expected clean Windows user' }
    Set-Location $quick
    Step 'Go Windows native regression'
    go test -count=1 -timeout=5m -v ./...
    Check-Exit 'Windows native tests'
    $env:PWSH = 'powershell.exe'
    go test -count=1 -v -run '^TestPowerShellInstaller(ConfigMatchesHelper|WritesTheSameFiles|RejectsInputLocally)$' ./connect
    Check-Exit 'PowerShell 5.1 config'
    Set-Location $env:GITHUB_WORKSPACE
    node --test --test-name-pattern="PowerShell restorer|quick start publishes" tests/restore-codex-config.test.mjs
    Check-Exit 'Quick start restore'
    $version = (Select-String -Path "$quick/connect/product.go" -Pattern 'Version\s+=\s+"([^"]+)"').Matches[0].Groups[1].Value
    Run-Script "$tools/windows_smoke.ps1" -New $exe -Previous docs/public/download/previous/usegoodai-quick-connect-windows-x64.exe -Version $version
    Run-Script "$tools/windows_image_upgrade.ps1" -Exe $exe
    Run-Script "$tools/windows_models_import.ps1" -Exe $exe
    Set-Location $quick
    Run-Script "$tools/windows_assistant_update.ps1" -Exe $exe
    python -c "import build; build.bundle_image_tool('windows-amd64.exe'); build.bundle_models_script()"
    Check-Exit 'Image import fixture'
    $testExe = Join-Path $temp 'test-image-import.exe'
    go build -tags desktop,production,wv2runtime.browser -ldflags '-H windowsgui -X main.serviceBaseURL=http://127.0.0.1:19471' -o $testExe .
    Check-Exit 'Image import fixture build'
    Run-Script "$tools/windows_image_import.ps1" -Exe $testExe
    Run-Script "$tools/windows_chinese_ui.ps1" -Exe $exe -ReportDir "$temp/helper-layout" -WindowsVersion $env:X64_VERSION -LayoutOnly -ClaudeLayout
    $layout = Get-Content -Raw -Encoding UTF8 "$temp/helper-layout/report.json" | ConvertFrom-Json
    if ($layout.failures.Count -or !$layout.groupNumberCopied -or $layout.firstScreens.Count -ne 7 -or $layout.exeSha256 -ne (Get-FileHash $exe).Hash) {
        throw 'Missing one or more layout, checkbox or clipboard results'
    }
} finally {
    Save-Evidence 'helper-smoke' @('*.png','*-window.json')
    Save-Evidence 'image-upgrade-window' @('*.*')
    Save-Evidence 'models-import-window' @('*.*')
    Save-Evidence 'assistant-update-window' @('report.json','*.png','*-window.json','download-server.log','failure-names.txt','AppData/UseGoodAI/QuickConnect/logs/*.txt')
    Save-Evidence 'image-import-window' @('report.json','import-*.png','import-*-window.json')
    Save-Evidence 'helper-layout'
}
Finish-Suite
