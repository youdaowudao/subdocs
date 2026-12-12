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
    ParseLink: async app => app==='bad' ? {ok:false, result:{tone:'error',message:'链接不完整。'}} : ({ ok: true, app, key:'example_test_website', name:'example' }),
  }
  const picker = {
    async Choices() {
      rows = apps.map(app => ({app, available: true, selected: !ready.includes(app), ready: ready.includes(app), canUpdate: mac && app === 'image' && ready.includes('outdated')}))
      return {rows: structuredClone(rows)}
    },
    async UpdateImage() {
      window.calls.push('image-update')
      if (window.failUpdate) throw '文件正在使用，请重试。'
      return '0.10.13'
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
      if (window.offline) {
        rows = rows.map(row => row.waiting ? {...row, waiting:false, message:'网络异常，无法获取或创建密钥。'} : row)
        return {rows: structuredClone(rows), website:'keys'}
      }
      return {rows: structuredClone(rows), website:'keys', note:'请在网站点「一键导入」，或粘贴密钥。'}
    },
    async Cancel() { window.calls.push('cancel') },
    async CancelWebsite() { window.calls.push('cancel-website') },
    async CopyLink() { window.calls.push('copy'); return true },
    async Supply(app) {
      window.calls.push(['supply', app])
      if (window.slowLink) await new Promise(resolve=>setTimeout(resolve,450))
      rows = rows.map(row => app === row.app ? {...row, selected:false, waiting:false, ready:true, imported:true} : row)
      return {rows: structuredClone(rows), ...(rows.some(row => row.waiting)
        ? {website:'keys',note:'在网站点对应的「一键导入」。没有密钥时先点「创建密钥」。'} : {})}
    }
  }
  window.go = { main: {App:main}, connect:{QuickConnect:picker} }
}
async function main() {
  const browser = await chromium.launch(fs.existsSync('/usr/bin/chromium') ? {executablePath:'/usr/bin/chromium'} : {})
  const errors = []
  const pageFor = async (mac, ready = []) => {
    const page = await browser.newPage({viewport:mac ? {width:382,height:548} : {width:420,height:690}})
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
    for (const mac of [false,true]) {
      const active=await pageFor(mac,['antigravity','models','claude'])
      await front(active,'#quick-submit')
      await active.evaluate(()=>{window.needKeys=true;window.slowLink=true})
      await active.click('#quick-submit')
      await front(active,'#quick-copy')
      await active.evaluate(()=>emit('import-link','bad'))
      await active.getByText('链接不完整。',{exact:true}).waitFor()
      await active.evaluate(()=>emit('import-link','antigravity'))
      await active.getByRole('button',{name:'正在接入…'}).waitFor()
      assert.equal(await active.locator('#quick-submit').isDisabled(),true)
      await front(active,'#quick-total')
      assert.deepEqual(await checked(active),['codex','image'])
      assert.match(await active.innerText('#quick-total'),/1 项，2 项未完成/)
      for (let i=0;i<2;i++) {
        await active.evaluate(()=>emit('import-link','codex'))
        await active.waitForFunction(n=>calls.filter(a=>Array.isArray(a)&&a[0]==='supply').length===n,i+2)
        await active.waitForFunction(()=>!document.querySelector('#quick-submit').disabled)
        assert.deepEqual(await checked(active),['image'])
        assert.match(await active.innerText('#quick-total'),/2 项，1 项未完成/)
        assert.match(await active.innerText('#quick-hint'),/还缺生图工具/)
      }
      await capture(active,mac?'mac-pending-legacy':'pending-legacy')
      await active.evaluate(()=>emit('import-link','image'))
      await active.locator('#quick-total').filter({hasText:'✓ 导入成功'}).waitFor()
      assert.equal((await active.evaluate(()=>calls)).includes('cancel'),false)
      await active.close()
    }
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
      for (const how of ['offline','edit','uncheck']) {
        const old = await pageFor(true,['codex','antigravity','models','outdated'])
        await old.evaluate(mode=>{window.needKeys=true;window.offline=mode==='offline'},how)
        await old.click('#quick-submit')
        await old.waitForFunction(()=>window.calls.includes('website') && document.querySelector('#quick-picker').getAttribute('aria-busy')==='false')
        const update='[aria-label="更新生图工具"]'
        if (how !== 'offline') {
          assert.equal(await old.locator(update).isVisible(),false)
          await old.click(how==='edit'?'[aria-label="填写生图工具密钥"]':'[data-app="image"] input[type=checkbox]')
        }
        assert.equal(await old.locator(update).isVisible(),true,'update available after '+how)
        await front(old,update)
        await old.click(update)
        assert.match(await old.innerText('#quick-hint'),/更新到 V0\.10\.13/)
        if (how==='offline') await old.click('[aria-label="填写生图工具密钥"]')
        assert.equal(await old.locator(update).isVisible(),false)
        assert.deepEqual(await checked(old),how==='uncheck'?[]:['image'])
        assert.equal(await old.locator('#quick-total').isVisible(),false)
        await old.close()
      }
      for (const hasKey of [false,true]) {
        const old = await pageFor(true, hasKey ? ['image','outdated'] : ['outdated'])
        const before = await checked(old)
        assert.equal(before.includes('image'), !hasKey)
        const update='[aria-label="更新生图工具"]'
        await front(old,update)
        await old.click('[aria-label="填写Codex密钥"]')
        const entry=old.locator('[aria-label="粘贴Codex密钥"]')
        await entry.fill('synthetic_draft')
        await old.evaluate(()=>{window.failUpdate = true})
        await old.click(update)
        assert.match(await old.innerText('#quick-hint'),/重试/)
        await front(old,update)
        await old.evaluate(()=>{window.failUpdate = false})
        await old.click(update)
        assert.match(await old.innerText('#quick-hint'),/更新到 V0\.10\.13/)
        assert.deepEqual(await checked(old),before)
        assert.equal(await entry.inputValue(),'synthetic_draft')
        assert.equal(await old.locator(update).isVisible(),false)
        assert.equal(await old.locator('#quick-total').isVisible(),false)
        assert.deepEqual(await old.evaluate(()=>calls),['image-update','image-update'])
        await old.close()
      }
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
