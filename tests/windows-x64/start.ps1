. "$PSScriptRoot/common.ps1"
try {
    Run-Script "$tools/windows_start_check.ps1" -Candidate $exe -Report "$temp/helper-start/report.json"
    if (!(Test-Path "$temp/helper-start/report.json")) { throw 'No startup evidence' }
} finally { Save-Evidence 'helper-start' }
Finish-Suite
