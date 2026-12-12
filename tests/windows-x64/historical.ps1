. "$PSScriptRoot/common.ps1"
# Only for the archived 1.2.4 diagnostics. The rejected link / command must
# actually reach the guest fixture. A CDP screenshot is not a desktop result.
if ($variant -notin 'entry','command') { throw 'Unexpected historical case' }
if (([Net.Dns]::GetHostAddresses('api.usegoodai.com') | ForEach-Object IPAddressToString) -join ',' -ne '127.0.0.1') {
    throw 'Expected only the local fixture'
}
$folder = "$variant-evidence"
$dir = "$temp/$folder"
$null = New-Item -Type Directory -Force $dir
$server = Start-Process python -ArgumentList '-B','tests/antigravity-entrypoints-mock.py',$dir,'--historical' -PassThru -WindowStyle Hidden
try {
    for ($i=0; $i -lt 30 -and !(Test-Path "$dir/server-ready") -and !$server.HasExited; $i++) { Start-Sleep -Milliseconds 500 }
    if ($server.HasExited -or !(Test-Path "$dir/server-ready")) { throw 'HTTPS fixture unavailable' }
    & pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/historical-$variant.ps1"
    Check-Exit "1.2.4 $variant"
    $result = if ($variant -eq 'entry') {'result.json'} else {'result.txt'}
    if (!(Test-Path "$dir/$result")) { throw 'No 1.2.4 result' }
    $records = @(Get-Content "$dir/mock-requests.jsonl" | ForEach-Object { $_ | ConvertFrom-Json })
    if (!($records | Where-Object { !$_.accepted -and $_.path -in '/v1/usage','/v1beta/models' })) {
        throw 'No rejected local request'
    }
} finally {
    if (!$server.HasExited) { $server.Kill() }
    Save-Evidence $folder @('result.*','assistant-link.png','mock-requests.jsonl','stdout.txt','stderr.txt')
}
'1.2.4 protocol and DOM diagnostics only. Visible desktop interaction unverified.' | Set-Content "$reportDir/scope.txt"
Finish-Suite
