$ErrorActionPreference='Stop'
if ((Get-CimInstance Win32_OperatingSystem).ProductType -ne 1) { throw 'Windows Server prohibited' }
$evidence=Join-Path $env:RUNNER_TEMP 'entry-evidence'
New-Item -ItemType Directory -Force $evidence | Out-Null
$exe=(Get-ChildItem -LiteralPath candidate -Filter '*.exe' | Select-Object -First 1).FullName
$version=(Get-Item -LiteralPath $exe).VersionInfo.FileVersion
if ($version -ne '1.2.4') { throw "Unexpected candidate version $version" }
$names=@('AGY_LLM_GATEWAY_URL','AGY_LLM_GATEWAY_API_KEY','AGY_LLM_GATEWAY_WIRE_PROTOCOL','AGY_LLM_GATEWAY_MODELS')
$before=@($names | ForEach-Object {[Environment]::GetEnvironmentVariable($_,'User')}) | ConvertTo-Json
# Official WebView2 local developer automation, only for this runner.
# Wails' loader replaces the environment variable during initialization.
# Use Microsoft's documented per-app HKCU debugger setting instead;
# it exists only on this disposable test runner and is restored below.
$policy='HKCU:\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments'
$exeName=Split-Path -Leaf $exe
$prior=(Get-ItemProperty -LiteralPath $policy -Name $exeName -ErrorAction SilentlyContinue).$exeName
New-Item -Path $policy -Force | Out-Null
New-ItemProperty -LiteralPath $policy -Name $exeName -Value '--remote-debugging-port=19987 --remote-debugging-address=127.0.0.1' -PropertyType String -Force | Out-Null
$env:AGY_ENTRY_EVIDENCE=$evidence
$p=Start-Process -FilePath $exe -PassThru
try {
  $registered=$false
  for ($i=0;$i -lt 90;$i++) {
    if (Test-Path 'HKCU:\Software\Classes\usegoodai\shell\open\command') {$registered=$true;break}
    Start-Sleep -Seconds 1
  }
  if (-not $registered) {throw 'Assistant did not register usegoodai protocol'}
  Start-Process 'usegoodai://import?v=2&app=antigravity&key=sk-fake-candidate-entry-20261127-310e67&name=Actions'
  @'
const fs=require('node:fs'),path=require('node:path');
const pause=ms=>new Promise(r=>setTimeout(r,ms));
async function main(){
  let page;
  for(let i=0;i<90;i++){
    try{
      const targets=await (await fetch('http://127.0.0.1:19987/json/list')).json();
      page=targets.find(t=>t.type==='page'&&t.webSocketDebuggerUrl);
      if(page)break;
    }catch{}
    await pause(1000);
  }
  if(!page)throw Error('WebView2 actual renderer unavailable');
  const ws=new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((resolve,reject)=>{ws.addEventListener('open',resolve,{once:true});ws.addEventListener('error',reject,{once:true});});
  let id=0;const pending=new Map();
  ws.addEventListener('message',ev=>{const msg=JSON.parse(String(ev.data));const p=pending.get(msg.id);if(!p)return;pending.delete(msg.id);if(msg.error)p.reject(Error('CDP error'));else p.resolve(msg.result);});
  const call=(method,params={})=>new Promise((resolve,reject)=>{const n=++id;pending.set(n,{resolve,reject});ws.send(JSON.stringify({id:n,method,params}));setTimeout(()=>{if(pending.delete(n))reject(Error('CDP timeout'))},10000).unref();});
  const evaluate=async expression=>(await call('Runtime.evaluate',{expression,returnByValue:true})).result.value;
  try{
    let result;
    for(let i=0;i<60;i++){
      result=await evaluate("({tool:document.querySelector('#shell')?.dataset.tool,version:document.querySelector('#version')?.textContent,notice:document.querySelector('#notice-text')?.textContent})");
      if(result?.tool==='antigravity'&&result.version==='1.2.4'&&result.notice?.includes('HTTP 401'))break;
      await pause(1000);
    }
    const shot=await call('Page.captureScreenshot',{format:'png'});
    fs.writeFileSync(path.join(process.env.AGY_ENTRY_EVIDENCE,'assistant-link.png'),Buffer.from(shot.data,'base64'));
    if(result?.tool!=='antigravity'||result.version!=='1.2.4'||!result.notice?.includes('HTTP 401'))throw Error('Antigravity link did not produce expected 401: '+JSON.stringify(result));
    await evaluate("document.querySelector('#tab-codex').click()");
    if(await evaluate("document.querySelector('#shell').dataset.tool")!=='codex')throw Error('Codex tab regression');
    await evaluate("document.querySelector('#tab-claude').click()");
    if(await evaluate("document.querySelector('#shell').dataset.tool")!=='claude')throw Error('Claude tab regression');
    fs.writeFileSync(path.join(process.env.AGY_ENTRY_EVIDENCE,'result.json'),JSON.stringify(result));
    console.log('Exact delivery EXE: protocol -> Antigravity tab -> native 401, old tabs preserved.');
  }finally{ws.close()}
}
main().catch(e=>{console.error(e.message);process.exitCode=1});
'@ | Set-Content -Encoding utf8 "$evidence/verify.cjs"
  node "$evidence/verify.cjs"
  if ($LASTEXITCODE -ne 0) {exit $LASTEXITCODE}
  $after=@($names | ForEach-Object {[Environment]::GetEnvironmentVariable($_,'User')}) | ConvertTo-Json
  if ($before -ne $after) {throw 'Rejected fake key changed the current user environment'}
} finally {
  Get-Process -ErrorAction SilentlyContinue | Where-Object {$_.Path -eq $exe} | Stop-Process -ErrorAction SilentlyContinue
  if ($null -eq $prior) {Remove-ItemProperty -LiteralPath $policy -Name $exeName -ErrorAction SilentlyContinue}
  else {Set-ItemProperty -LiteralPath $policy -Name $exeName -Value $prior}
  $logs=Join-Path $env:LOCALAPPDATA 'UseGoodAI/QuickConnect/logs'
  if (Test-Path $logs) {Copy-Item "$logs/*" $evidence -ErrorAction SilentlyContinue}
}
