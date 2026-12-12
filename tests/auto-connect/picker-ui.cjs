// Run with Playwright and an isolated mock of the Wails bridge. Native
// delivery is tested separately on the desktop runners.
'use strict'
const assert = require('node:assert/strict')
const path = require('node:path')
const fs = require('node:fs')
const {pathToFileURL} = require('node:url')
const { chromium } = require(process.env.PLAYWRIGHT_PATH || 'playwright')
const dest = process.argv[2]
const asset = f => path.join(__dirname, '../../usegoodai-codex-installer/quick-connect/frontend', f)
if (dest) fs.mkdirSync(dest, { recursive: true })
function bridge({mac, ready}) {
  const apps = mac ? ['codex', 'image', 'antigravity', 'models'] : ['codex', 'image', 'claude', 'antigravity']
  let rows = []
  const events = {}
  window.calls = []
  window.emit = (name, value) => events[name](value)
  window.runtime = { EventsOn: (name, fn) => { events[name] = fn } }
  const status = async () => ({state:'none'})
  const main = {
    Info: async () => ({version:'test'}), Status:status, ClaudeStatus:status, ImageStatus:status,
    ModelsStatus:status, AntigravityStatus:status, CheckUpdate: async () => ({}),
    TakeLaunchLinks: async () => [], ClipboardKey: async () => '',
    ParseLink: async app => ({ ok: true, app, key:'example_test_website', name:'example' }),
  }
  const picker = {
    async Choices() {
      rows = apps.map(app => ({app, available: true, selected: !ready.includes(app), ready: ready.includes(app)}))
      return {rows: structuredClone(rows)}
    },
    async Run(picks, keys) {
      window.calls.push(['run', picks, Object.keys(keys)])
      const entries = rows.map(row => {
        if (!picks.includes(row.app)) return {...row, selected:false}
        if (window.needKeys && !keys[row.app]) return {...row, selected:true, waiting:true}
        if (window.fail === row.app) return {...row, selected:true, message:'文件正被占用，请关闭软件后重试。'}
        return {...row, selected:false, ready:true, imported:true, waiting:false,
          message: '网络异常，暂时查不到余额。请重新打开软件，新建对话。'}
      })
      rows = entries
      return {rows: structuredClone(entries)}
    },
    async Website() {
      window.calls.push('website')
      return {rows: structuredClone(rows), website:'keys', note:'请在网站点「一键导入」，或粘贴密钥。'}
    },
    async Cancel() { window.calls.push('cancel') },
    async CancelWebsite() { window.calls.push('cancel-website') },
    async CopyLink() { window.calls.push('copy'); return true },
    async Supply(app) {
      window.calls.push(['supply', app])
      rows = rows.map(row => app === row.app ? {...row, selected:false, waiting:false, ready:true, imported:true} : row)
      return {rows: structuredClone(rows)}
    }
  }
  window.go = { main: {App:main}, connect:{QuickConnect:picker} }
}
async function main() {
  const browser = await chromium.launch(fs.existsSync('/usr/bin/chromium') ? {executablePath:'/usr/bin/chromium'} : {})
  const errors = []
  const pageFor = async (mac, ready = []) => {
    const page = await browser.newPage({viewport:mac ? {width:372,height:462} : {width:420,height:690}})
    page.setDefaultTimeout(4000)
    page.on('pageerror', error => {errors.push(String(error)); console.error(error.message)})
    await page.addInitScript(bridge, {mac, ready})
    await page.goto(pathToFileURL(asset(mac ? 'mac.html' : 'index.html')).href)
    await page.locator('#quick-picker').waitFor({state:'attached'})
    return page
  }
  const capture = (page, name) => dest && page.screenshot({path:path.join(dest, name + '.png')})
  const checked = page => page.locator('#quick-rows :checked').evaluateAll(boxes => boxes.map(box => box.value))
  const front = async (page, what) => {
    await page.locator(what).waitFor({state:'visible'})
    assert.equal(await page.locator(what).evaluate(el => {
      const r=el.getBoundingClientRect()
      return r.width>0 && r.height>0 && r.top>=0 && r.bottom<=innerHeight && r.left>=0 && r.right<=innerWidth &&
        el.contains(document.elementFromPoint(r.x+r.width/2,r.y+r.height/2))
    }), true, what+' must be visible and unobstructed')
  }
  try {
    const win = await pageFor(false)
    await front(win, '#quick-submit')
    assert.deepEqual(await checked(win), ['codex','image','claude','antigravity'])
    await capture(win,'initial')
    for (const box of await win.locator('#quick-rows input[type=checkbox]').all()) await box.click()
    assert.equal(await win.locator('#quick-submit').isDisabled(),true)
    await win.click('.quick-close')
    await front(win, '#quick-open')
    await capture(win, 'home')
    await win.reload()
    await win.waitForFunction(() => document.querySelector('#quick-picker') && window.go && updateReady)
    assert.equal(await win.locator('#quick-picker').isVisible(),false)
    await win.click('#quick-open')
    await win.evaluate(() => {window.fail = 'image'})
    await win.click('#quick-submit')
    await front(win,'#quick-total')
    assert.match(await win.innerText('#quick-total'),/3 项，1 项未完成/)
    assert.deepEqual(await checked(win), ['image'])
    await capture(win,'partial')
    await win.evaluate(() => {window.fail = ''})
    await win.click('#quick-submit')
    assert.match(await win.innerText('#quick-total'),/导入成功/)
    assert.deepEqual((await win.evaluate(() => calls)).at(-1), ['run',['image'],[]])
    await front(win, '#quick-submit')
    await capture(win,'complete')
    await win.click('#quick-submit')
    await front(win,'#quick-open')

    const image = await pageFor(false, ['codex', 'claude', 'antigravity'])
    await front(image,'#quick-submit')
    assert.deepEqual(await checked(image), ['image'])
    await image.evaluate(() => {window.needKeys = true})
    await image.click('#quick-submit')
    await image.getByText('即将打开浏览器获取密钥…').waitFor()
    await image.click('#quick-copy')
    assert.match(await image.innerText('#quick-copy'),/已复制/)
    await capture(image, 'waiting')
    await image.evaluate(() => emit('import-link','image'))
    await front(image,'#quick-total')
    assert.deepEqual(await image.evaluate(() => calls), [['run',['image'],[]],'website','copy',['supply','image']])
    const manual = await pageFor(false, ['codex','image','claude','antigravity'])
    await manual.click('#quick-open')
    await manual.getByLabel('填写Codex密钥').click()
    const field = manual.getByLabel('粘贴Codex密钥')
    assert.equal(await field.getAttribute('type'),'password')
    await field.fill('synthetic_key_offline')
    await field.press('Enter')
    await front(manual,'#quick-total')
    assert.equal(await manual.locator('.quick-key').evaluateAll(fields => fields.every(input => !input.value)),true)
    assert.deepEqual(await manual.evaluate(() => calls), [['run',['codex'],['codex']]])
    if (fs.existsSync(asset('mac.html'))) {
      const mac = await pageFor(true)
      await front(mac,'#quick-submit')
      assert.deepEqual(await checked(mac),['codex','image','antigravity','models'])
      await capture(mac,'mac-initial')
      await mac.click('#quick-submit')
      await front(mac,'#quick-total')
      await front(mac,'#quick-submit')
      assert.match(await mac.innerText('#quick-total'),/导入成功/)
      await capture(mac,'mac-complete')
      await mac.click('#quick-submit')
      assert.equal(await mac.locator('#quick-total').isVisible(),false)
    }
    assert.deepEqual(errors,[])
    console.log('Picker UI passed on Chromium '+browser.version())
  } finally { await browser.close() }
}
main().catch(error => {console.error(error); process.exitCode = 1})

