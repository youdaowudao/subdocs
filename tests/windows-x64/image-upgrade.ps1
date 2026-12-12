. "$PSScriptRoot/common.ps1"
Step 'Native Windows PowerShell installer and x64 image upgrade'
python -B tests/image-upgrade-native.py
Check-Exit 'Native installer'
Copy-Item test-results/image-upgrade-native.json "$reportDir/image-upgrade-native.json"
$proof = Get-Content "$reportDir/image-upgrade-native.json" -Raw -Encoding UTF8 | ConvertFrom-Json
if ($proof.platform -ne 'windows/amd64' -or $proof.scenarios.Count -ne 4 -or $proof.shell -notmatch '^5\.1') {
    throw 'No native upgrade evidence'
}
Step 'Upgrade UI regression'
node --test tests/image-upgrade-ui.test.mjs
Check-Exit 'Image upgrade UI'
Finish-Suite
