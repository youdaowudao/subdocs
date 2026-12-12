. "$PSScriptRoot/common.ps1"
# A blocked launch can prevent the driver's finally block from running.
# Keep the last foreground and the completed steps outside that process.
$dest = "$reportDir/helper-start"
. "$tools/windows_desktop_ready.ps1" -Evidence $dest -Library
$target = "$dest/report.json"
$arguments = "-NoProfile -NonInteractive -STA -File `"$tools/windows_start_check.ps1`" -Candidate `"$exe`" -Report `"$target`""
$job = Start-Process powershell.exe -WindowStyle Hidden -PassThru -ArgumentList $arguments
try {
    while (!$job.WaitForExit(15000)) {
        Capture 'last-desktop'
        Describe ([DesktopReadyNative]::GetForegroundWindow()) | ConvertTo-Json | Set-Content "$dest/last-foreground.json" -Encoding UTF8
    }
    if ($job.ExitCode -ne 0) {throw "Startup test failed ($($job.ExitCode)). See report.json and steps.txt."}
    $proof = Get-Content $target -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($proof.problems.Count -or !$proof.defender_defaults.candidate.opened -or !$proof.damaged_profile.candidate_again.uses_saved -or
        !$proof.no_webview.candidate.input_verified -or !$proof.no_webview.candidate.launcher_exited -or
        $proof.candidate_sha256 -ne (Get-FileHash $exe).Hash) {throw 'Incomplete startup evidence'}
    foreach ($stage in 'window','idle','empty','invalid') {
        if (!(Test-Path "$dest/screens/4-fallback-$stage.png")) {throw "Missing console screen $stage"}
    }
} finally {
    if (!$job.HasExited) { $job.Kill() }
}
Finish-Suite
