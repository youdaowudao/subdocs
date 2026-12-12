. "$PSScriptRoot/common.ps1"
# These jobs diagnose cache files and DOM state. Use windows_chinese_ui.ps1
# for desktop acceptance, including the visible editor and real input.
Step 'Localization diagnostics only. Visible desktop interaction unverified.'
# Keep the existing scenarios, repetition count and report folders. Repeated
# runs have distinct variant IDs, and therefore distinct evidence archives.
switch -Regex ($variant) {
    '^persistence-candidate-[12]$' {
        $file='chinese-cache-persistence'; $folder='cache-persistence'
        $params=@('-Variant','candidate')
    }
    '^probe-(block|longhang)-[1-4]$' {
        $file='chinese-cache-probe'; $folder='cache-probe'
        $params=@('-Network',$Matches[1])
    }
    '^reproduction-(block|longhang)-[1-4]$' {
        $file='chinese-cache-reproduction'; $folder='reproduction'
        $params=@('-Network',$Matches[1])
    }
    '^torn-log$' {
        $file='chinese-cache-probe'; $folder='torn-log'
        $params=@('-Network','block','-WalFault','torn-tail')
    }
    '^cleanup$' {
        $file='chinese-failure-cleanup'; $folder='failure-cleanup'; $params=@()
    }
    '^main-window$' {
        $file='chinese-main-window'; $folder='main-window'; $params=@()
    }
    '^repeat-(online|blackhole)-(apikey|login)$' {
        $file='chinese-repeat-session'; $folder='repeat-session'
        $params=@('-Network',$Matches[1],'-Auth',$Matches[2])
    }
    '^cdp$' {
        $file='codex-chinese-cdp'; $folder='cdp'; $params=@()
    }
    '^desktop-(block|blackhole|longhang|dns-fail|polluted|online)-(apikey|login)$' {
        $file='codex-chinese-desktop'; $folder='codex-chinese'
        $params=@('-Script','docs/public/install/chinese.ps1','-Network',$Matches[1],'-Expect','pass','-Auth',$Matches[2],'-Locale','override','-Stress','5')
    }
    default {throw 'Unknown localization scenario'}
}
try {
    $params += @('-ReportDir', "$temp/$folder")
    Run-Script "$env:GITHUB_WORKSPACE/tests/$file.ps1" @params
    $proof = if ($variant -eq 'cdp') {'cdp-results.json'} else {'report.json'}
    if (!(Test-Path "$temp/$folder/$proof")) {throw 'Missing localization report'}
    $record = Get-Content "$temp/$folder/$proof" -Encoding UTF8 -Raw | ConvertFrom-Json
    if ($record.failures.Count) { throw 'Localization diagnostics reported failures' }
    'Diagnostics only. Visible desktop interaction unverified.' | Set-Content "$reportDir/scope.txt"
} finally { Save-Evidence $folder }
Finish-Suite
