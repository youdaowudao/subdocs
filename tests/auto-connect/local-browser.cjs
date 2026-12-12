// Linux supplementary evidence. Runs the same Go receiver as the desktop
// browser matrix. All data is synthetic and both origins are loopback.
const { chromium } = require(process.env.PLAYWRIGHT_PATH || 'playwright')
const http = require('node:http')
const fs = require('node:fs')
const path = require('node:path')
const { spawn } = require('node:child_process')
const assert = require('node:assert/strict')
const { setTimeout: delay } = require('node:timers/promises')
const directory = process.env.PROBE_EVIDENCE
const server = http.createServer((req, res) => {
  const asset = { '/auto-connect': 'auto-connect.html', '/fixture.mjs': 'fixture.mjs', '/website.mjs': 'website.mjs' }[req.url.split("?")[0]]
  if (!asset) { res.writeHead(404); res.end(); return }
  res.setHeader('Content-Type', asset.endsWith('html') ? 'text/html; charset=utf-8' : 'text/javascript')
  res.end(fs.readFileSync(path.join(__dirname, asset)))
})
async function run() {
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve))
  const site = 'http://127.0.0.1:' + server.address().port
  const browser = await chromium.launch({executablePath:process.env.CHROMIUM || '/usr/bin/chromium'})
  try {
    for (const mode of ['full', 'partial']) {
      const folder = path.join(directory, mode)
      fs.mkdirSync(folder, { recursive: true })
      for (const file of ['closed', 'received', 'start']) fs.rmSync(path.join(folder, file), {force:true})
      const child = spawn(process.env.PROBE_EXE, ['-test.run=^TestBrowserProbe$', '-browser-probe', folder, '-browser-site', site, '-browser-case', mode], {stdio: 'inherit'})
      const page = await browser.newPage()
      try {
        const start = path.join(folder, 'start')
        for (let i = 0; !fs.existsSync(start) && i < 80; i++) await delay(50)
        const target = fs.readFileSync(start, 'utf8').trim()
        page.on('pageerror', e => console.error(e.message))
        page.on('response', r => {if (r.status()>=400) console.error(new URL(r.url()).pathname.split('/')[1], r.status())})
        await page.goto(target,{waitUntil:'commit'})
        await page.getByText('已交给助手，请返回查看结果。').waitFor({timeout:7000})
        assert.equal(new URL(page.url()).hash,'')
        await page.screenshot({path:path.join(folder, 'result.png')})
        for(let i=0; !fs.existsSync(path.join(folder, 'closed')) && i<40;i++) await delay(100)
        assert.equal(fs.readFileSync(path.join(folder, 'closed'),'utf8').trim(),'callback')
        await assert.rejects(fetch(target))
        console.log('PASS',mode,await browser.version(),fs.readFileSync(path.join(folder,'received'),'utf8').trim())
      } catch(e) {
        console.error((await page.locator('body').innerText()).slice(0,150))
        throw e
      } finally { if(child.exitCode===null) child.kill(); await page.close() }
    }
  } finally { await browser.close() }
}
run().catch(e => {console.error(e.message);process.exitCode=1}).finally(()=>server.close())
