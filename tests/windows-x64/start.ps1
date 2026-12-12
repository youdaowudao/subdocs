. "$PSScriptRoot/common.ps1"
# A blocked launch can prevent the driver's finally block from running.
# Keep the last foreground and the completed steps outside that process.
$dest = "$reportDir/helper-start"
. "$tools/windows_desktop_ready.ps1" -Evidence $dest -Library
$target = "$dest/report.json"
$arguments = "-NoProfile -NonInteractive -STA -File `"$tools/windows_start_check.ps1`" -Candidate `"$exe`" -Report `"$target`""
$job = Start-Process powershell.exe -WindowStyle Minimized -PassThru -ArgumentList $arguments
$captures = 0
$nextCapture = Get-Date
try {
    while (!$job.WaitForExit(800)) {
        # Start-Process waits inside the launching PowerShell process while
        # the shell displays its Open File dialog. Keep the download mark.
        $front = Describe ([DesktopReadyNative]::GetForegroundWindow())
        if ($front.pid -eq $job.Id -and $front.class -eq '#32770' -and
            $front.title -in @('打开文件 - 安全警告', 'Open File - Security Warning')) {
            $h = [IntPtr]$front.hwnd
            $dialog = [System.Windows.Automation.AutomationElement]::FromHandle($h)
            $controls = $dialog.FindAll($desc,$all)
            $names = @($controls | ForEach-Object { $_.Current.Name })
            $runButton = @($controls | Where-Object {
                $_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -and
                $_.Current.Name -match '^(运行(\(&?R\))?|&?Run)$'
            })
            $captures++
            Capture "open-file-$captures"
            $names | Set-Content "$dest/open-file-$captures.txt" -Encoding UTF8
            $files = @($names | Where-Object {$_ -match '(^|\\)(1\.)?UseGoodAI中转快速接入助手\.exe$'})
            if (!$files.Count -or $runButton.Count -ne 1 -or $captures -gt 12) {
                throw 'Unexpected file name or controls in the Open File dialog'
            }
            Click-Visible $runButton[0] $h
            if ([DesktopReadyNative]::GetForegroundWindow() -eq $h) {throw 'Open File prompt did not close'}
        }
        if ((Get-Date) -lt $nextCapture) {continue}
        $nextCapture = (Get-Date).AddSeconds(15)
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
