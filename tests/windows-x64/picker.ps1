. "$PSScriptRoot/common.ps1"
if ($variant -notin 'batch','legacy') { throw 'Invalid picker case' }
try {
    python -B tests/auto-connect/desktop.py $exe $variant
    Check-Exit 'Visible picker and browser'
    $result = Get-Content "$temp/picker-report/report.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    if (!$result.success -or $result.architecture -ne 'AMD64' -or $result.mode -ne $variant -or
        $result.sha -ne $env:GITHUB_SHA -or $result.executable -ne (Get-FileHash $exe).Hash) { throw 'Invalid picker report' }
    if ($variant -eq 'batch' -and (!$result.offline_rewrite -or !$result.image_only_recovered)) {
        throw 'Offline reconnect or image-only recovery missing'
    }
    foreach ($file in 'submitted.png','start.png','finish.png','finish-controls.txt') {
        if (!(Test-Path "$temp/picker-report/$file")) { throw "Missing $file" }
    }
    if ($variant -eq 'batch' -and (!$result.offline_rewrite -or !(Test-Path "$temp/picker-report/offline.png"))) {
        throw 'Missing offline rewrite evidence'
    }
    if ($variant -eq 'legacy' -and !(Test-Path "$temp/picker-report/codex-1-covered-control.png")) {
        throw 'Missing negative control'
    }
} finally { Save-Evidence 'picker-report' }
Finish-Suite
