. "$PSScriptRoot/common.ps1"
try {
    Step 'Launch the bundled helper and use the selected model in the official Codex app'
    python -B tests/domestic-models-desktop.py
    Check-Exit 'Desktop task'
    $proof = Get-Content "$temp/domestic-desktop/report.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($proof.stage -ne 'passed' -or $proof.sha -ne $env:GITHUB_SHA -or $proof.cpu -ne 'AMD64' -or
        $proof.bundle -ne (Get-FileHash docs/public/download/usegoodai-tools.zip).Hash -or !$proof.requests.Count) {
        throw 'Missing model import, task request or relaunch evidence'
    }
} finally {
    Save-Evidence 'domestic-desktop'
    Save-Evidence 'models-import-window' @('report.json','*.png')
}
Finish-Suite
