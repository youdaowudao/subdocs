$ErrorActionPreference = 'Stop'
if (Test-Path 'C:\OEM\local-site\ca.pem') {
    & certutil.exe -addstore -f Root 'C:\OEM\local-site\ca.pem'
    if ($LASTEXITCODE) { throw 'Could not install the disposable fixture CA' }
    Add-Content -Encoding ASCII -Path "$env:SystemRoot\System32\drivers\etc\hosts" -Value "`r`n127.0.0.1 api.usegoodai.com"
    & ipconfig.exe /flushdns
}
if ((Test-Path 'C:\OEM\test.json') -and (Get-Content C:\OEM\test.json -Raw | ConvertFrom-Json).suite -eq 'start') {
    # This is the dedicated startup test's existing profile. The test checks
    # effective values again after logon, before the product is launched.
    try {
        Set-MpPreference -DisableRealtimeMonitoring $false -DisableBehaviorMonitoring $false -DisableIOAVProtection $false `
            -MAPSReporting Advanced -SubmitSamplesConsent SendSafeSamples -CloudBlockLevel Default -PUAProtection Enabled -ErrorAction Stop
    } catch { Write-Warning 'Defender profile not set during setup; guest must verify effective state.' }
}
$action = New-ScheduledTaskAction -Execute 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' -Argument '-NoLogo -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\OEM\guest.ps1'
$trigger = New-ScheduledTaskTrigger -AtLogOn -User 'UseGoodAITest'
$principal = New-ScheduledTaskPrincipal -UserId 'UseGoodAITest' -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName 'UseGoodAI-ChineseUI' -Action $action -Trigger $trigger -Principal $principal -Force | Out-Null
# OEM setup can finish either before or after the first interactive logon.
# Start now when that user already has a desktop; otherwise AtLogOn starts it.
try { Start-ScheduledTask -TaskName 'UseGoodAI-ChineseUI' -ErrorAction Stop } catch { }
