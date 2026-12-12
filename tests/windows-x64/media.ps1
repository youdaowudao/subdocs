. "$PSScriptRoot/common.ps1"
$releases = 'docs/public/install/usegoodai-imagines-tool/releases'
function MediaTool([string]$version) {
    $name = "usegoodai-imagines-tool-v$version-windows-amd64.exe"
    $directory = "$releases/v$version"
    $digest = (Get-FileHash "$directory/$name" -Algorithm SHA256).Hash
    if (!(Select-String -Path "$directory/SHA256SUMS" -Pattern ("^$digest\s+"+[regex]::Escape($name)+'$') -Quiet)) {
        throw "Missing or invalid media tool $version"
    }
    return "$directory/$name"
}
Step "Media $variant"
$tool = MediaTool '0.10.13'
switch -Regex ($variant) {
    '^progress-(pwsh7|powershell51)$' {
        $folder = 'image-progress/report'
        $driverArgs = @('tests/image-progress-codex.py', '--tool', $tool)
        if ($variant -eq 'progress-powershell51') {
            if (Get-Command pwsh.exe -ErrorAction SilentlyContinue) {throw 'Expected only Windows PowerShell 5.1'}
            $driverArgs += '--powershell51'
        } elseif (!(Get-Command pwsh.exe -ErrorAction SilentlyContinue)) {throw 'PowerShell 7 missing'}
    }
    '^vpn-(0\.10\.1[23])$' {
        $folder = 'image-rule-repro/report'
        $driverArgs = @('tests/image-vpn-proxy-windows.py', '--tool', (MediaTool $Matches[1]))
    }
    '^(native|desktop)$' {
        $folder = "video-media-$variant"
        python -c "import hashlib,pathlib; p=pathlib.Path('$releases/v0.10.13'); assert all(hashlib.sha256((p/n).read_bytes()).hexdigest()==h for h,n in (line.split() for line in (p/'SHA256SUMS').read_text().splitlines()))"
        Check-Exit 'Frozen media binaries'
        $script = if ($variant -eq 'native') {'tests/video-media-v0109.py'} else {'tests/video-media-desktop-v0109-windows.py'}
        $driverArgs = @($script, '--tool', $tool, '--output', "$temp/$folder", '--audio', 'tests/fixtures/video-media-v01012/synthetic-tone.mp3')
        if ($variant -eq 'native') { $driverArgs += @('--previous', (MediaTool '0.10.12')) }
    }
    default {throw 'Invalid media test variant'}
}
try {
    python -B @driverArgs
    Check-Exit "Media $variant"
    if (!(Test-Path "$temp/$folder/report.json")) {throw 'No media report'}
} finally {
    if ($variant -eq 'native') { Save-Evidence $folder @('report.json') }
    else { Save-Evidence $folder }
}
Finish-Suite
