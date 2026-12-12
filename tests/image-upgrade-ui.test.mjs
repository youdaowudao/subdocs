import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import vm from 'node:vm'

const source = readFileSync(new URL('../usegoodai-codex-installer/quick-connect/frontend/app.js', import.meta.url), 'utf8')

function imagePanel(image, key = '') {
  const elements = new Map()
  const element = (id) => {
    if (!elements.has(id)) elements.set(id, {
      textContent: '', value: '', dataset: {}, style: {}, hidden: false, disabled: false,
      classList: { add() {}, remove() {}, toggle() {} },
      handlers: {}, addEventListener(name, handler) { this.handlers[name] = handler },
      setAttribute() {}, focus() {}, prepend() {},
    })
    return elements.get(id)
  }
  const calls = []
  const window = { addEventListener() {} }
  const context = vm.createContext({
    window, document: { getElementById: element, createElement: () => element('created'), addEventListener() {} },
    setTimeout: () => 0, clearTimeout() {}, console,
  })
  vm.runInContext(source, context)
  // Startup is waiting for the bridge. Exercise the real rendered image panel.
  window.go = { main: { App: {
    UpdateImage: async () => { calls.push('update'); return { tone: 'success', message: 'updated' } },
    InstallImage: async (input) => { calls.push(['install', input]); return { tone: 'success', message: 'installed' } },
  } } }
  vm.runInContext(`tool = 'image'; state.image = ${JSON.stringify(image)}; keyInput.value = ${JSON.stringify(key)}; render();`, context)
  return { context, element, calls }
}

test('shows the installed old version and the update button even without a key', async () => {
  for (const key of ['', 'sk-****-masked']) {
    const panel = imagePanel({ state: key ? 'outdated' : 'nokey', version: '0.9.1', bundled: '0.9.6', updateAvailable: true, key })
    assert.equal(panel.element('connect-label').textContent, '一键更新到 V0.9.6')
    assert.equal(vm.runInContext('cardFor().title', panel.context).includes('V0.9.1 已安装，可更新到 V0.9.6'), true)
    assert.equal(vm.runInContext('imageGuide()', panel.context).includes(key ? '不需要重新粘贴' : '升级不需要 Key'), true)
    let clipboardReads = 0
    panel.context.window.go.main.App.ClipboardKey = async () => { clipboardReads += 1; return 'synthetic-unrelated-key' }
    await vm.runInContext('fillFromClipboard()', panel.context)
    assert.equal(clipboardReads, 0)
    vm.runInContext('submit()', panel.context)
    await new Promise((resolve) => setImmediate(resolve))
    assert.deepEqual(panel.calls, ['update'])
  }
})

test('pasting a replacement key uses key validation and installation explicitly', async () => {
  const panel = imagePanel({ state: 'outdated', version: '0.9.1', bundled: '0.9.6', updateAvailable: true, key: 'masked' }, 'synthetic-replacement-key')
  assert.equal(panel.element('connect-label').textContent, '一键导入生图工具')
  vm.runInContext('submit()', panel.context)
  await new Promise((resolve) => setImmediate(resolve))
  assert.deepEqual(panel.calls, [['install', 'synthetic-replacement-key']])
})

test('an installed newer version is shown as preserved instead of offered a downgrade', () => {
  const panel = imagePanel({ state: 'ready', version: '0.10.0', bundled: '0.9.6', key: 'masked' })
  assert.equal(panel.element('connect-label').textContent, '保留已安装的 V0.10.0')
  assert.equal(vm.runInContext('imageGuide()', panel.context).includes('不降级'), true)
})

test('domestic models show when to import or refresh GPT-6.3 Astra', () => {
  for (const state of ['none', 'active', 'inactive']) {
    const panel = imagePanel({ state: 'none' })
    vm.runInContext(`state.models = {state: '${state}', count: 10}; setTool('models')`, panel.context)
    assert.match(panel.element('notice-text').textContent, /GPT-6\.3 Astra/)
    assert.equal(panel.element('connect-label').textContent, state === 'active' ? '重新导入国产模型' : '导入国产模型')
    assert.equal(panel.element('remove-models').hidden, state === 'none')
  }
})

test('the three tabs keep quick connect available and fold away the manual form', () => {
  const panel = imagePanel({ state: 'outdated', updateAvailable: true });
  const run = (code) => vm.runInContext(code, panel.context);
  run("state.models = { state: 'inactive' }; state.status = { state: 'none', appInstalled: true }; setTool('codex')");
  assert.equal(panel.element('connect-label').textContent, '一键连接');
  assert.equal(panel.element('page-intro').hidden, false);
  assert.equal(panel.element('status').hidden, false);
  assert.equal(panel.element('connect-form').hidden, true);
  assert.equal(panel.element('manual-entry').hidden, false);
  assert.equal(panel.element('manual-options').hidden, false);
  assert.equal(panel.element('go-image-state').textContent, '可更新');
  assert.equal(panel.element('go-models-state').textContent, '需重新导入');
  assert.equal(panel.element('tools').hidden, false);

  run("state.claude = { state: 'none' }; setTool('claude')");
  assert.equal(panel.element('connect-label').textContent, '一键连接');
  assert.equal(panel.element('connect-form').hidden, true);
  assert.equal(panel.element('manual-options').hidden, false);
  assert.equal(panel.element('tools').hidden, true);

  run("state.antigravity = { state: 'none', cliDetected: true }; setTool('antigravity')");
  assert.equal(panel.element('manual-options').hidden, false);
  assert.equal(panel.element('connect-label').textContent, '一键连接');
  assert.equal(panel.element('connect-form').hidden, true);

  run("setTool('image')");
  assert.equal(panel.element('page-intro').hidden, true);
  assert.equal(panel.element('manual-entry').hidden, true);
  assert.equal(panel.element('connect-form').hidden, false);
})

test('manual connection preserves the empty-key prompt, reads clipboard and collapses on success', async () => {
  const panel = imagePanel({ state: 'none' });
  const run = (code) => vm.runInContext(code, panel.context);
  const app = panel.context.window.go.main.App;
  const manual = panel.element('manual-entry');
  let clipboard = 'sk-stale-clipboard-fixture';
  let reads = 0;
  app.ClipboardKey = async () => {
    reads++;
    return clipboard;
  };
  app.Connect = async (key) => {
    panel.calls.push(key);
    return key
      ? { tone: 'success', status: { state: 'usegoodai', name: '编程密钥', key: 'sk-fixture****masked' } }
      : { tone: 'error', message: '还没有输入密钥。', action: 'open-site' };
  };
  run("state.status = { state: 'none', appInstalled: true }; setTool('codex')");
  await run('fillFromClipboard()');
  assert.equal(reads, 0);
  clipboard = '';
  manual.handlers.click();
  assert.equal(panel.element('connect-form').hidden, false);
  run('submit()');
  await new Promise((resolve) => setImmediate(resolve));
  assert.deepEqual(panel.calls, ['']);
  assert.equal(panel.element('notice-text').textContent, '还没有输入密钥。');
  assert.equal(panel.element('connect-form').hidden, false);

  manual.handlers.click();
  clipboard = 'sk-synthetic-clipboard-key';
  manual.handlers.click();
  await new Promise((resolve) => setImmediate(resolve));
  run('submit()');
  await new Promise((resolve) => setImmediate(resolve));
  assert.deepEqual(panel.calls, ['', clipboard]);
  assert.equal(panel.element('status-title').textContent, '已接入 UseGoodAI');
  assert.equal(panel.element('status-name').textContent, '编程密钥');
  assert.equal(panel.element('status-key').textContent, 'sk-fixture****masked');
  assert.equal(panel.element('page-intro').hidden, false);
  assert.equal(panel.element('connect-form').hidden, true);
});

test('image setup opens the API keys page and the footer opens the site homepage', () => {
  const panel = imagePanel({ state: 'none' });
  const app = panel.context.window.go.main.App;
  app.OpenAPIKeys = () => panel.calls.push('keys');
  app.OpenSite = () => panel.calls.push('home');
  vm.runInContext("setTool('codex'); setTool('image')", panel.context);
  const notice = panel.element('notice-action');
  assert.equal(notice.hidden, false);
  assert.equal(notice.textContent, '打开中转站 API 密钥页');
  notice.handlers.click();
  panel.element('open-site').handlers.click();

  vm.runInContext("showNotice('error', '还没有输入密钥。', 'open-site')", panel.context);
  assert.equal(notice.textContent, '打开中转站网站');
  notice.handlers.click();
  assert.deepEqual(panel.calls, ['keys', 'home', 'home']);
});

test('Antigravity download guidance reflects App detection, not connection status; no model count', async () => {
  const panel = imagePanel({ state: 'none' });
  const run = (code) => vm.runInContext(code, panel.context);
  const app = panel.context.window.go.main.App;
  run("tool = 'antigravity'; state.antigravity = null; render()");
  assert.equal(panel.element('get-app').hidden, true);
  assert.match(panel.element('status-title').textContent, /正在检测/);
  app.AntigravityStatus = async () => ({ state: 'none', appDetected: true });
  await run('refreshAntigravityStatus()');
  assert.equal(panel.element('get-app').hidden, true);
  assert.equal(panel.element('status-title').textContent, '还没连接');
  assert.match(panel.element('status-key').textContent, /已检测到/);
  app.AntigravityStatus = async () => ({ state: 'none', appDetected: false });
  await run('refreshAntigravityStatus()');
  assert.equal(panel.element('get-app').hidden, false);
  assert.equal(panel.element('status-title').textContent, '未检测到 Antigravity App 或 CLI');
  assert.match(panel.element('status-key').textContent, /已安装可直接连接/);
  app.AntigravityStatus = async () => ({ state: 'none', appDetected: false, cliDetected: true });
  await run('refreshAntigravityStatus()');
  assert.equal(panel.element('get-app').hidden, true);
  assert.match(panel.element('status-key').textContent, /已检测到 Antigravity CLI/);
  app.AntigravityStatus = async () => ({ state: 'usegoodai', appDetected: true, key: 'sk-masked', models: 20 });
  await run('refreshAntigravityStatus()');
  assert.equal(panel.element('get-app').hidden, true);
  assert.equal(panel.element('status-key').textContent, 'sk-masked');
  assert.equal(panel.element('status-title').textContent, '已接入 UseGoodAI');
  app.AntigravityStatus = async () => ({ state: 'other', appDetected: true, issue: '检测到其他网关配置' });
  await run('refreshAntigravityStatus()');
  assert.equal(panel.element('status-title').textContent, '尚未接入 UseGoodAI');
  assert.equal(panel.element('status-key').textContent, '');
});

test('the assistant checks silently and asks before downloading a new Windows version', async () => {
  const panel = imagePanel({ state: 'none' })
  const run = (code) => vm.runInContext(code, panel.context)
  const app = panel.context.window.go.main.App
  const banner = panel.element('assistant-update')
  const message = panel.element('assistant-update-message')
  const button = panel.element('assistant-update-button')
  run('updateReady = true')
  banner.hidden = true
  panel.element('notice').hidden = true
  panel.element('version').textContent = '1.2.10'
  app.CheckAssistantUpdate = async () => { throw new Error('offline') }
  await run('checkAssistantUpdate(bridge())')
  assert.equal(banner.hidden, true)
  assert.equal(panel.element('update-check-notice').hidden, true)
  await run('checkAssistantUpdate(bridge(), true)')
  assert.equal(panel.element('update-check-message').textContent, 'offline')

  app.CheckAssistantUpdate = async () => ''
  run("setTool('claude')")
  panel.element('check-update-link').handlers.click()
  await new Promise((resolve) => setImmediate(resolve))
  assert.match(panel.element('update-check-message').textContent, /最新版 1.2.10/)

  app.CheckAssistantUpdate = async () => '1.1.23'
  app.DownloadAssistantUpdate = async () => { panel.calls.push('download'); return '校验失败' }
  app.RestartAssistantUpdate = async () => { panel.calls.push('restart'); return '' }
  await run('checkAssistantUpdate(bridge())')
  assert.equal(banner.hidden, false)
  assert.match(message.textContent, /1\.1\.23/)
  assert.deepEqual(panel.calls, [])
  await button.handlers.click()
  assert.deepEqual(panel.calls, ['download'])
  assert.equal(button.textContent, '重试更新')
  assert.equal(button.disabled, false)

  app.DownloadAssistantUpdate = async () => { panel.calls.push('download'); return '' }
  await button.handlers.click()
  assert.deepEqual(panel.calls, ['download', 'download', 'restart'])
})

test('a manual check on Claude reports its failure while a connection is in progress', async () => {
  const panel = imagePanel({ state: 'none' })
  const run = (code) => vm.runInContext(code, panel.context)
  let failCheck
  panel.context.window.go.main.App.CheckAssistantUpdate = () => new Promise((_, reject) => { failCheck = reject })
  run("updateReady = true; setTool('claude')")
  panel.element('check-update-link').handlers.click()
  assert.equal(panel.element('update-check-message').textContent, '检查中…')
  run("setBusy(true); showNotice('info', '正在连接…')")
  failCheck('下载站返回 HTTP 503')
  await new Promise((resolve) => setImmediate(resolve))
  assert.equal(panel.element('update-check-notice').hidden, false)
  assert.equal(panel.element('update-check-message').textContent, '下载站返回 HTTP 503')
  assert.equal(panel.element('notice-text').textContent, '正在连接…')
})

test('the Chinese card shows its progress while PowerShell is open', async () => {
  const panel = imagePanel({ state: 'none' })
  vm.runInContext("state.status = { state: 'usegoodai' }; setTool('codex')", panel.context)
  panel.element('manual-entry').handlers.click()
  panel.element('key').value = 'sk-unsubmitted-draft'
  let finishChinese
  panel.context.window.go.main.App.RunChinese = () => new Promise((resolve) => { finishChinese = resolve })
  const button = panel.element('run-chinese')
  const run = button.handlers.click()
  assert.equal(button.disabled, true)
  assert.equal(panel.element('run-chinese-state').textContent, '正在中文化…')
  finishChinese({ tone: 'success', message: '中文化完成' })
  await run
  assert.equal(button.disabled, false)
  assert.equal(panel.element('run-chinese-state').textContent, '没梯子才用')
  assert.equal(panel.element('notice-text').textContent, '中文化完成')
  assert.equal(panel.element('connect-form').hidden, false)
  assert.equal(panel.element('key').value, 'sk-unsubmitted-draft')
})

test('startup takes pending website links before enabling or checking for updates', async () => {
  const panel = imagePanel({ state: 'none' })
  const run = (code) => vm.runInContext(code, panel.context)
  const { window } = panel.context
  window.runtime = { EventsOn() {} }
  window.go.connect = { QuickConnect: {} }
  window.createQuickPicker = () => ({ open: () => assert.fail('queued link triggered the picker'), opened: () => false })
  let takeLinks
  let finishCheck
  let finishImport
  const app = window.go.main.App
  Object.assign(app, {
    Info: async () => ({ version: '1.2.10' }),
    Status: async () => null,
    ImageStatus: async () => null,
    ModelsStatus: async () => null,
    ClaudeStatus: async () => null,
    AntigravityStatus: async () => null,
    TakeLaunchLinks: () => new Promise((resolve) => { takeLinks = resolve }),
    ParseLink: () => new Promise((resolve) => { finishImport = resolve }),
    CheckAssistantUpdate: () => new Promise((resolve) => { finishCheck = resolve }),
  })

  const startup = run('start()')
  await new Promise((resolve) => setImmediate(resolve))
  panel.element('check-update-link').handlers.click()
  assert.equal(finishCheck, undefined)
  takeLinks(['synthetic-pending-link'])
  await startup
  assert.equal(panel.element('check-update-link').disabled, true)
  assert.equal(panel.element('update-check-notice').hidden, true)
  finishCheck('1.2.11')
  await new Promise((resolve) => setImmediate(resolve))
  assert.equal(panel.element('assistant-update-button').disabled, true)
  finishImport({ ok: false, result: { tone: 'error', message: '导入链接无效' } })
  await new Promise((resolve) => setImmediate(resolve))
  assert.equal(panel.element('notice-text').textContent, '导入链接无效')
  assert.equal(panel.element('assistant-update-button').disabled, false)
  assert.equal(panel.element('assistant-update-message').textContent, '新版 1.2.11')
})

test('website image import stays on the image page and merges clicks in progress', async () => {
  const panel = imagePanel({ state: 'none' })
  const run = (code) => vm.runInContext(code, panel.context)
  const app = panel.context.window.go.main.App
  const wait = () => new Promise((resolve) => setImmediate(resolve))
  let release
  const codexAuth = { key: 'sk-codex-fixture' }
  let imageKey
  app.ParseLink = async () => ({ ok: true, app: 'image', key: 'sk-image-fixture' })
  app.Import = async (key) => { codexAuth.key = key }
  app.ImportImage = async (key) => {
    panel.calls.push('image')
    await new Promise((resolve) => { release = resolve })
    imageKey = key
    return { tone: 'success', message: '画图密钥已导入', image: { state: 'ready', version: '0.9.6', key: 'masked' } }
  }
  run("setTool('codex'); enqueueLink('image-link'); enqueueLink('image-link')")
  await wait()
  assert.deepEqual(panel.calls, ['image'])
  run("enqueueLink('image-link')")
  release()
  await wait()
  assert.deepEqual(panel.calls, ['image'])
  assert.equal(run('tool'), 'image')
  assert.equal(panel.element('notice-text').textContent, '画图密钥已导入')
  assert.equal(panel.element('status-title').textContent, 'V0.9.6 已安装')
  assert.equal(imageKey, 'sk-image-fixture')
  assert.equal(codexAuth.key, 'sk-codex-fixture')

  run("enqueueLink('image-link')")
  await wait()
  release()
  await wait()
  assert.deepEqual(panel.calls, ['image', 'image'])
  assert.equal(run('tool'), 'image')
  assert.equal(codexAuth.key, 'sk-codex-fixture')
})

test('legacy imports choose before writing unless received on the image page', async () => {
  const panel = imagePanel({ state: 'none' })
  const run = (code) => vm.runInContext(code, panel.context)
  const app = panel.context.window.go.main.App
  const wait = () => new Promise((resolve) => setImmediate(resolve))
  let choose
  panel.context.selectLegacyTarget = () => new Promise((resolve) => { choose = resolve })
  run('chooseImportTarget = selectLegacyTarget')
  app.ParseLink = async () => ({ ok: true, app: 'codex', needsTarget: true, key: 'sk-image-fixture' })
  app.Import = async () => { panel.calls.push('codex') }
  app.ImportImage = async () => {
    panel.calls.push('image')
    return { tone: 'error', message: '这把密钥不能画图。' }
  }
  run("setTool('codex'); enqueueLink('old-link')")
  await wait()
  assert.deepEqual(panel.calls, [])
  choose('')
  await wait()
  assert.deepEqual(panel.calls, [])

  run("enqueueLink('old-link')")
  await wait()
  choose('image')
  await wait()
  assert.deepEqual(panel.calls, ['image'])
  assert.equal(panel.element('notice-text').textContent, '这把密钥不能画图。')
  assert.equal(run('tool'), 'image')

  run("setBusy(true, '正在更新…'); enqueueLink('old-link'); setTool('codex'); setBusy(false); nextLink()")
  await wait()
  assert.deepEqual(panel.calls, ['image', 'image'])
  assert.equal(run('tool'), 'image')
})

for (const [target, method] of [['codex', 'Import'], ['claude', 'ImportClaude']]) {
  test(`an explicit ${target} link switches from the image page before starting its import`, async () => {
    const panel = imagePanel({ state: 'ready', version: '0.9.6', key: 'masked' })
    const app = panel.context.window.go.main.App
    const key = `sk-${target}-fixture`
    const result = { tone: 'success', message: '密钥已导入' }
    let finish
    app.ParseLink = async () => ({ ok: true, app: target, key })
    app[method] = async (input) => {
      panel.calls.push([target, input, vm.runInContext('tool', panel.context)])
      return new Promise((resolve) => { finish = resolve })
    }
    app.ImportImage = async () => { panel.calls.push('image') }

    vm.runInContext("enqueueLink('explicit-target')", panel.context)
    await new Promise((resolve) => setImmediate(resolve))
    assert.deepEqual(panel.calls, [[target, key, target]])
    finish(result)
    await new Promise((resolve) => setImmediate(resolve))
    assert.equal(vm.runInContext('tool', panel.context), target)
    assert.equal(panel.element('notice-text').textContent, result.message)
  })
}
