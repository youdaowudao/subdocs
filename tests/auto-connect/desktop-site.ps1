param([string]$Exe,[ValidateSet('codex','image')][string]$App,[string]$Label,[string]$EvidenceDir)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../usegoodai-codex-installer/quick-connect/tools/windows_desktop_ready.ps1" -Evidence $EvidenceDir -Library
$sent=$false
$confirmed=$false
$switched=$false
$end=(Get-Date).AddSeconds(35)
try {
  do {
    Start-Sleep -Milliseconds 550
    $handle=Owner-Root ([DesktopReadyNative]::GetForegroundWindow())
    $fg=Describe $handle
    $front=Get-Process -Id $fg.pid -ErrorAction SilentlyContinue
    if ($front.Path -ieq $Exe) {
      if ($sent) {
        Capture "$Label-handler"
        Write-Host "PASS browser clicked $Label and returned to the running helper, native prompt=$confirmed"
        exit 0
      }
      if (!$switched) {
        [System.Windows.Forms.SendKeys]::SendWait('%{TAB}')
        $switched=$true
      }
      continue
    }
    if ($fg.name -ne 'msedge') {Complete-Transient @{foreground=$fg};continue}
    $panel=[System.Windows.Automation.AutomationElement]::FromHandle($handle)
    $items=@($panel.FindAll($desc,$all) | Where-Object {!$_.Current.IsOffscreen})
    $titles=@($items|ForEach-Object {([string]$_.Current.Name).Trim()})
    $buttons=@($items|Where-Object {$_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -and $_.Current.IsEnabled})
    if (!$sent) {
      if ($titles -notcontains 'Test import keys') {continue}
      $target=@($buttons|Where-Object {$_.Current.Name.Trim() -eq "Import $App"})
      if ($target.Count -ne 1) {continue}
      Capture "$Label-keys"
      Click-Visible $target[0] $handle
      $sent=$true
    } elseif (!$confirmed -and ($titles -match 'UseGoodAI|usegoodai\.com') -and $titles -contains 'Cancel') {
      $open=@($buttons|Where-Object {$_.Current.Name.Trim() -match '^Open( |$)'})
      if ($open.Count -ne 1) {continue}
      Capture "$Label-dialog"
      Click-Visible $open[0] $handle
      $confirmed=$true
    }
  } while ((Get-Date) -lt $end)
  throw "Browser handoff incomplete for $Label (button=$sent, prompt=$confirmed)"
} catch {
  Capture "$Label-site-failure"
  $titles | Where-Object {$_ -notmatch 'test-(image|codex)|usegoodai://'} | Set-Content -Encoding UTF8 "$EvidenceDir/$Label-site.txt"
  throw
}
