. "$PSScriptRoot/common.ps1"
if (!$env:PREVIEW_ORIGIN) {throw 'No preview for this commit'}
Set-Location $quick
go test -c -o "$temp/loopback.exe" ./connect
Check-Exit 'Go handoff listener'
Set-Location $env:GITHUB_WORKSPACE
$folder = "$temp/loopback-evidence"
try {
    Step 'Visible browser handoff'
    python -B tests/auto-connect/browser_probe.py --evidence $folder --listener "$temp/loopback.exe" --preview $env:PREVIEW_ORIGIN
    Check-Exit 'Browser handoff'
    if (!(Test-Path "$folder/*.png") -and !(Get-ChildItem $folder -Recurse -Filter '*.png')) {throw 'No browser screenshots'}
} finally {
    if (Test-Path $folder) {
        try {
            . "$tools/windows_desktop_ready.ps1" -Evidence $folder -Library
            Get-ChildItem $folder -Filter '*.png' -File -Recurse | ForEach-Object {
                $text = (Read-PrivacyScreen $_.FullName).text
                "$($_.Directory.Name)/$($_.Name) $text"
            } | Set-Content -Encoding UTF8 "$folder/screen-text.log"
        } finally { Save-Evidence 'loopback-evidence' }
    }
}
Finish-Suite
