'use strict';

const $ = (id) => document.getElementById(id);
const keyInput = $('key');
const connectButton = $('connect');
const restoreButton = $('restore');
const removeButton = $('remove-models');
const updateButton = $('assistant-update-button');
const updateCheckButton = $('check-update-link');
const manualEntry = $('manual-entry');
const connectForm = $('connect-form');
const noticeAction = $('notice-action');
const updateCheckNotice = $('update-check-notice');
const chineseButton = $('run-chinese');
const shell = $('shell');
let quickPicker;

// The three tabs share the connection form. Image and model tools reuse it
// for installation and import.
const TOOLS = {
  codex: {
    label: 'Codex 状态',
    quick: true,
    button: '一键连接',
    placeholder: '粘贴 API Key',
    restoreTip: '改回 OpenAI 官方账号登录',
  },
  image: {
    label: '生图工具',
    button: '一键导入生图工具',
    placeholder: '粘贴画图分组的 API Key，或在网站点「一键导入」',
    guide: '选画图分组的密钥，在网站点「一键导入」或粘贴到下方。',
  },
  claude: {
    label: 'Claude',
    quick: true,
    button: '一键连接',
    placeholder: '粘贴 API Key',
    restoreTip: '改回 Anthropic 官方账号登录',
  },
  antigravity: {
    label: 'Antigravity App / CLI',
    quick: true,
    button: '一键连接',
    placeholder: '粘贴 API Key',
    restoreTip: '改回接入前设置，彻底退出并重新打开 App 或终端',
  },
  models: {
    label: '国产模型',
    button: '导入国产模型',
    guide: '将 GPT-6.3 Astra 和 10 个国产模型加入菜单。保留原有接口和 Key，导入后会关闭 Codex。',
  },
};
const CODEX_TITLES = {
  none: '还没连接',
  other: '尚未接入 UseGoodAI',
};
const CLAUDE_TITLES = {
  notinstalled: '没检测到 Claude 桌面版',
  detectionfailed: 'Claude 安装状态检测失败',
  none: '还没连接',
  other: '尚未接入 UseGoodAI',
};
const CONFIRM_MS = 6000;

const CONNECTED_TITLE = '已接入 UseGoodAI';

let busy = false;
let manualExpanded = false;
let copyFeedbackTimer = 0;
let tool = 'codex';
let state = { status: null, image: null, models: null, claude: null, antigravity: null };
let confirming = null; // 'import' or 'remove' while waiting for a second click
let confirmTimer = 0;
const queuedLinks = [];
let activeLink = null;
let assistantUpdateVersion = '';
let assistantUpdateDownloaded = false;
let updateReady = false;
let updateChecking = false;
let antigravityStatusRequest = 0;

function bridge() {
  return window.go && window.go.main && window.go.main.App;
}

function waitForBridge() {
  return new Promise((resolve) => {
    const started = Date.now();
    (function check() {
      if (bridge() && window.runtime) return resolve(bridge());
      if (Date.now() - started > 5000) return resolve(bridge());
      setTimeout(check, 30);
    })();
  });
}

// The card at the top shows whichever tool is open.
function cardFor() {
  if (tool === 'image') {
    const image = state.image || { state: 'none' };
    const titles = {
      none: '未安装',
      ready: `V${image.version} 已安装`,
      nokey: `V${image.version} 已安装，缺少 Key`,
      outdated: `V${image.version} 已安装，可更新到 V${image.bundled}`,
      repair: '生图程序缺失，需要修复',
      unmanaged: '有生图文件，但无法确认版本',
    };
    const ok = image.state === 'ready';
    return {
      state: ok ? 'ok' : image.state === 'none' ? 'none' : 'other',
      title: image.updateAvailable
        ? `V${image.version} 已安装，可更新到 V${image.bundled}${image.key ? '' : '，尚未配置 Key'}`
        : titles[image.state] || titles.none,
      name: image.shared ? '与 Codex 共用' : image.name || '',
      key: image.key || '',
    };
  }
  if (tool === 'models') {
    const models = state.models || { state: 'none' };
    if (models.state === 'active') return { state: 'ok', title: `已导入 ${models.count} 个国产模型`, name: '', key: '' };
    if (models.state === 'inactive') {
      return { state: 'other', title: '需要重新导入', name: '', key: '重新连接 Codex 后，国产模型要再导入一次' };
    }
    return { state: 'none', title: '还没导入', name: '', key: '' };
  }
  if (tool === 'claude') {
    const claude = state.claude;
    if (!claude) return { state: 'loading', title: '正在读取…', name: '', key: '' };
    const connected = claude.state === 'usegoodai';
    if (claude.state === 'notinstalled') {
      return { state: 'none', title: CLAUDE_TITLES.notinstalled, name: '', key: '先装好软件，再回来点一键连接', download: true };
    }
    if (claude.state === 'detectionfailed') {
      return { state: 'other', title: CLAUDE_TITLES.detectionfailed, name: '', key: '点一键连接重试，查看具体提示' };
    }
    return {
      state: connected ? 'ok' : claude.state === 'none' ? 'none' : 'other',
      title: connected ? CONNECTED_TITLE : CLAUDE_TITLES[claude.state] || CLAUDE_TITLES.other,
      name: connected ? claude.name || '' : '',
      key: connected ? claude.key || '' : '',
    };
  }
  if (tool === 'antigravity') {
    const status = state.antigravity;
    if (!status) return { state: 'loading', title: '正在检测 Antigravity…', name: '', key: '' };
    if (status.issue) return { state: 'other', title: '尚未接入 UseGoodAI', name: '', key: '' };
    const connected = status.state === 'usegoodai';
    if (connected) return { state: 'ok', title: CONNECTED_TITLE, name: status.name || '', key: status.key || '' };
    if (!status.appDetected && !status.cliDetected) return { state: 'none', title: '未检测到 Antigravity App 或 CLI', name: '',
      key: '已安装可直接连接；尚未安装请先下载', download: true };
    const detected = status.appDetected && status.cliDetected ? 'Antigravity App 和 CLI' : status.appDetected ? 'Antigravity App' : 'Antigravity CLI';
    return { state: status.state === 'none' ? 'none' : 'other',
      title: status.state === 'none' ? '还没连接' : '接入配置已变更', name: '', key: `已检测到 ${detected}` };
  }
  const status = state.status;
  if (!status) return { state: 'loading', title: '正在读取…', name: '', key: '' };
  const connected = status.state === 'usegoodai';
  if (status.state === 'none' && !status.appInstalled) {
    return { state: 'none', title: '没检测到 Codex 软件', name: '', key: '先装好 ChatGPT（含 Codex），再回来点一键连接', download: true };
  }
  return {
    state: connected ? 'ok' : status.state === 'none' ? 'none' : 'other',
    title: connected ? CONNECTED_TITLE : CODEX_TITLES[status.state] || CODEX_TITLES.other,
    name: connected ? status.name || '' : '',
    key: connected ? status.key || '' : '',
  };
}

function renderCard() {
  const card = cardFor();
  const showGuide = Boolean(TOOLS[tool].quick);
  $('page-intro').hidden = !showGuide;
  $('manual-options').hidden = !showGuide;
  const status = $('status');
  status.dataset.state = card.state;
  status.hidden = false;
  $('status-label').textContent = TOOLS[tool].label;
  $('status-title').textContent = card.title;
  $('status-key').textContent = card.key;
  const name = $('status-name');
  name.textContent = card.name;
  name.title = card.name;
  name.hidden = card.name === '';
  $('get-app').hidden = !card.download;
  $('get-group').hidden = tool === 'antigravity';
  $('status-key').classList.toggle('hint', Boolean(card.download));
}

// Keep the tool names stable while their status changes.
function renderEntries() {
  const image = state.image || { state: 'none' };
  const imageStates = {
    ready: '已安装',
    outdated: '可更新',
    nokey: '缺少画图密钥',
    repair: '待修复',
    unmanaged: '版本待确认',
  };
  $('go-image-state').textContent = image.updateAvailable ? '可更新' : imageStates[image.state] || '未安装';
  $('go-image').dataset.state = image.state === 'ready' && !image.updateAvailable ? 'done' : image.state === 'none' ? '' : 'attention';

  const models = state.models || { state: 'none' };
  const modelsStates = { active: '已导入', inactive: '需重新导入' };
  $('go-models-state').textContent = modelsStates[models.state] || '未导入';
  $('go-models').dataset.state = models.state === 'active' ? 'done' : models.state === 'inactive' ? 'attention' : '';

  // The image tool and the domestic models belong to Codex, so the Claude
  // page shows none of the entries.
  $('tools').hidden = tool === 'claude' || tool === 'antigravity';
  $('tools-group').hidden = $('tools').hidden;
  chineseButton.hidden = tool !== 'codex';
  $('go-codex').hidden = tool === 'codex' || tool === 'claude' || tool === 'antigravity';
  for (const name of ['image', 'models']) {
    $(`go-${name}`).hidden = name === tool;
  }
  for (const name of ['codex', 'claude', 'antigravity']) {
    const pressed = name === 'codex' ? ['codex','image','models'].includes(tool) : name === tool;
    $(`tab-${name}`).setAttribute('aria-pressed', String(pressed));
  }
}

// Updating software never requires a key. Pasting a new key explicitly
// chooses the separate install/key-replacement action.
function savedImageKey() {
  const image = state.image;
  return Boolean(image && image.key && (image.state === 'ready' || image.state === 'outdated'));
}

function installedImage() {
  const image = state.image;
  return Boolean(image && image.version && ['ready', 'outdated', 'nokey', 'repair'].includes(image.state));
}

function usesImageUpdate() {
  return tool === 'image' && installedImage() && keyInput.value.trim() === '';
}

function newerImageInstalled() {
  const image = state.image;
  return installedImage() && image.bundled && image.version !== image.bundled && !image.updateAvailable;
}

function imageGuide() {
  if (!installedImage()) return TOOLS.image.guide;
  const image = state.image;
  if (newerImageInstalled()) return `本机 V${image.version} 比助手内置的 V${image.bundled} 更新，保留当前版本，不降级。`;
  const first = image.updateAvailable
    ? '直接点「一键更新」。'
    : '可以直接修复安装文件。';
  return first + (savedImageKey()
    ? '已有密钥保持不变，不需要重新粘贴；要换密钥才填写新的或在网站点「一键导入」。'
    : '升级不需要 Key；画图前再填写画图分组密钥或到网站点「一键导入」。');
}

function guideFor(name) {
  if (name === 'models' && state.models?.state === 'active') {
    return '菜单里没有 GPT-6.3 Astra？重新导入即可更新。保留原有接口和 Key，导入后会关闭 Codex。';
  }
  return name === 'image' ? imageGuide() : TOOLS[name].guide;
}

function idleLabel() {
  if (usesImageUpdate()) {
    if (newerImageInstalled()) return `保留已安装的 V${state.image.version}`;
    return state.image.updateAvailable ? `一键更新到 V${state.image.bundled}` : '重新安装当前版本';
  }
  if (tool === 'models') {
    if (confirming === 'import') return '确认导入（会关闭 Codex）';
    return state.models && state.models.state === 'active' ? '重新导入国产模型' : TOOLS.models.button;
  }
  return TOOLS[tool].button;
}

function render() {
  renderCard();
  renderEntries();
  const hasGuide = Boolean(TOOLS[tool].quick);
  $('connection-card').classList.toggle('subtool', !hasGuide);
  manualEntry.hidden = !hasGuide;
  manualEntry.setAttribute('aria-expanded', String(manualExpanded));
  connectForm.hidden = hasGuide && !manualExpanded;
  if (!busy) $('connect-label').textContent = idleLabel();
  keyInput.placeholder = tool === 'image' && savedImageKey() ? '已有密钥；要换密钥才粘贴新的' : TOOLS[tool].placeholder || '';
  connectButton.classList.toggle('confirm', confirming === 'import');
  removeButton.hidden = tool !== 'models' || !state.models || state.models.state === 'none';
  removeButton.textContent = confirming === 'remove' ? '确认移除（会关闭 Codex）' : '移除国产模型';
  $('restore-anchor').hidden = tool !== 'codex' && tool !== 'claude' && tool !== 'antigravity';
  restoreButton.textContent = tool === 'antigravity' ? '恢复接入前设置' : '恢复官方登录';
  if (TOOLS[tool].restoreTip) $('restore-tip').textContent = TOOLS[tool].restoreTip;
}

function absorb(result) {
  if (result.status) state.status = result.status;
  if (result.image) state.image = result.image;
  if (result.models) state.models = result.models;
  if (result.claude) state.claude = result.claude;
  if (result.antigravity) state.antigravity = result.antigravity;
}

function showNotice(tone, text, action) {
  const notice = $('notice');
  notice.dataset.tone = tone;
  $('notice-imported').hidden = true;
  const paragraph = $('notice-text');
  paragraph.textContent = text;
  noticeAction.hidden = action !== 'open-site' && action !== 'open-api-keys';
  noticeAction.dataset.action = action || '';
  noticeAction.textContent = action === 'open-api-keys' ? '打开中转站 API 密钥页' : '打开中转站网站';
  notice.hidden = false;
}

function showResult(result, connecting = false) {
  absorb(result);
  if (result.imported) keyInput.value = '';
  if (connecting && manualExpanded && result.tone !== 'error' && cardFor().state === 'ok') {
    manualExpanded = false;
    keyInput.value = '';
  }
  render();
  showNotice(result.tone, result.message, result.action);
  $('notice-imported').hidden = !result.imported;
}

function setBusy(on, label) {
  if (on) antigravityStatusRequest++;
  busy = on;
  for (const button of [connectButton, restoreButton, removeButton, $('go-codex'), $('go-image'), $('go-models'),
    $('tab-codex'), $('tab-claude'), $('tab-antigravity'), $('get-official'), $('get-group'), manualEntry, chineseButton]) {
    button.disabled = on;
  }
  syncUpdateButtons();
  connectButton.classList.toggle('busy', on && Boolean(label));
  $('connect-label').textContent = on && label ? label : idleLabel();
}

async function refreshAntigravityStatus() {
  const app = bridge();
  if (tool !== 'antigravity' || busy || !app || !app.AntigravityStatus) return;
  const request = ++antigravityStatusRequest;
  try {
    const status = await app.AntigravityStatus();
    if (request !== antigravityStatusRequest || busy) return;
    state.antigravity = status;
    if (tool === 'antigravity') renderCard();
  } catch (_) {
    // Keep the last known state. A detection error is not an uninstall.
  }
}

function cancelConfirm() {
  clearTimeout(confirmTimer);
  confirming = null;
}

function askConfirm(what) {
  cancelConfirm();
  confirming = what;
  confirmTimer = setTimeout(() => {
    confirming = null;
    render();
  }, CONFIRM_MS);
  render();
}

function setTool(next) {
  if (next === tool) return;
  cancelConfirm();
  updateCheckNotice.hidden = true;
  tool = next;
  manualExpanded = false;
  shell.dataset.tool = tool;
  keyInput.value = '';
  shell.classList.remove('activating');
  void shell.offsetWidth; // restart the sweep
  shell.classList.add('activating');
  setTimeout(() => shell.classList.remove('activating'), 950);
  render();
  if (tool === 'codex' || tool === 'claude' || tool === 'antigravity') {
    $('notice').hidden = true;
  } else {
    const action = tool === 'image' && !savedImageKey() ? 'open-api-keys' : '';
    showNotice(tool, guideFor(tool), action);
  }
  if (tool === 'image' && !savedImageKey()) keyInput.focus();
  if (tool === 'claude' || tool === 'codex' || tool === 'antigravity') fillFromClipboard();
  if (tool === 'antigravity') void refreshAntigravityStatus();
}

async function run(label, notice, action, { connecting = false } = {}) {
  setBusy(true, label);
  showNotice('info', notice);
  try {
    const result = await action();
    if (tool === 'models' && result.tone !== 'error') setTool('codex');
    showResult(result, connecting);
  } catch (error) {
    showNotice('error', '操作没有完成，请再试一次。');
  } finally {
    if (!activeLink) {
      setBusy(false);
      nextLink();
    }
  }
}

function submit() {
  if (tool === 'models') {
    if (confirming !== 'import') {
      askConfirm('import');
      return;
    }
    cancelConfirm();
    run('正在导入…', '正在导入国产模型…', () => bridge().ImportModels());
    return;
  }
  const key = keyInput.value;
  if (usesImageUpdate()) {
    run('正在更新…', '正在更新生图程序，保留原有密钥配置…', () => bridge().UpdateImage());
    return;
  }
  if (tool === 'image') {
    run('正在安装…', '正在检查密钥能否画图…', () => bridge().InstallImage(key));
    return;
  }
  if (tool === 'antigravity') {
    run('正在连接…', '正在检查 Gemini 分组的可用模型…', () => bridge().ConnectAntigravity(key), { connecting: true });
    return;
  }
  if (tool === 'claude') {
    run('正在连接…', '正在接入 Claude…', () => bridge().ConnectClaude(key), { connecting: true });
    return;
  }
  run('正在连接…', '正在接入 Codex…', () => bridge().Connect(key), { connecting: true });
}

function chooseImportTarget() {
  const dialog = $('import-target');
  return new Promise((resolve) => {
    dialog.returnValue = '';
    dialog.addEventListener('close', () => resolve(dialog.returnValue), { once: true });
    dialog.showModal();
  });
}

async function importLink({ raw, imageWasOpen }) {
  let parsed;
  try {
    parsed = await bridge().ParseLink(raw);
  } catch (error) {
    if (quickPicker?.opened()) quickPicker.setHint('链接未能导入，请重试。');
    else showNotice('error', '操作没有完成，请再试一次。');
    return;
  }
  if (!parsed.ok) {
    if (quickPicker?.opened()) quickPicker.setHint(parsed.result.message);
    else showResult(parsed.result);
    return;
  }
  const target = parsed.needsTarget
    ? (imageWasOpen ? 'image' : await chooseImportTarget())
    : parsed.app;
  const name = parsed.name || '';
  if (target && quickPicker?.opened()) {
    if (await quickPicker.supply(target, parsed.key, name)) return;
    await quickPicker.close(false);
  }
  switch (target) {
    case 'image': {
      setTool('image');
      const notice = name ? `正在把「${name}」导入生图工具…` : '正在把密钥导入生图工具…';
      await run('正在导入…', notice, () => bridge().ImportImage(parsed.key, name));
      break;
    }
    case 'claude': {
      setTool('claude');
      const notice = name ? `正在把「${name}」接入 Claude…` : '正在把密钥接入 Claude…';
      await run('正在连接…', notice, () => bridge().ImportClaude(parsed.key, name), { connecting: true });
      break;
    }
    case 'antigravity': {
      setTool('antigravity');
      await run('正在连接…', '正在接入 Antigravity…', () => bridge().ImportAntigravity(parsed.key, name), { connecting: true });
      break;
    }
    case 'codex': {
      setTool('codex');
      const notice = name ? `正在把「${name}」接入 Codex…` : '正在把密钥接入 Codex…';
      await run('正在连接…', notice, () => bridge().Import(parsed.key, name), { connecting: true });
      break;
    }
    default:
      showNotice('info', '已取消导入密钥。');
  }
}

function enqueueLink(raw) {
  raw = raw.trim();
  if (!raw || activeLink?.raw === raw || queuedLinks.some((link) => link.raw === raw)) return;
  queuedLinks.push({ raw, imageWasOpen: tool === 'image' });
  nextLink();
}

async function nextLink() {
  if (busy || quickPicker?.working || activeLink || queuedLinks.length === 0) return;
  activeLink = queuedLinks.shift();
  setBusy(true, '正在读取导入链接…');
  try {
    await importLink(activeLink);
  } finally {
    activeLink = null;
    setBusy(false);
    nextLink();
  }
}

async function fillFromClipboard() {
  // Upgrades never import clipboard credentials automatically, including
  // installations whose image key is currently missing.
  if (busy || quickPicker?.opened() || connectForm.hidden || tool === 'models' || (tool === 'image' && installedImage()) || keyInput.value.trim() !== '' || !bridge()) return;
  const asked = tool;
  try {
    const key = await bridge().ClipboardKey();
    // The window may have moved on while the clipboard was read.
    if (!key || busy || connectForm.hidden || tool !== asked || keyInput.value.trim() !== '') return;
    keyInput.value = key;
    $('connect-label').textContent = idleLabel();
  } catch (error) {
    // The clipboard may be busy; the user can still paste by hand.
  }
}

// The button says whether the saved image key or the typed one is used.
keyInput.addEventListener('input', () => {
  if (!busy) $('connect-label').textContent = idleLabel();
});

manualEntry.addEventListener('click', () => {
  if (busy) return;
  manualExpanded = !manualExpanded;
  render();
  if (manualExpanded) {
    keyInput.focus();
    fillFromClipboard();
  }
});

connectForm.addEventListener('submit', (event) => {
  event.preventDefault();
  if (!busy) submit();
});

for (const name of ['codex', 'image', 'models']) {
  $(`go-${name}`).addEventListener('click', () => {
    if (!busy) setTool(name);
  });
}

for (const name of ['codex', 'claude', 'antigravity']) {
  $(`tab-${name}`).addEventListener('click', () => {
    tabsUsed = true;
    if (!busy) setTool(name);
  });
}

// New users may not notice the two tabs, so each one pulses once: Codex 5
// seconds after opening, Claude after 20. Nothing pulses once a tab was
// clicked, while working, or for the page already open (Claude).
const TAB_HINTS = [['codex', 5000], ['claude', 20000]];
let tabsUsed = false;

function hintTab(name) {
  if (tabsUsed || busy || (name === 'claude' && tool === 'claude') || (name === 'codex' && tool !== 'codex')) return;
  const tab = $(`tab-${name}`);
  tab.classList.remove('hint');
  void tab.offsetWidth;
  tab.classList.add('hint');
  tab.addEventListener('animationend', () => tab.classList.remove('hint'), { once: true });
}

$('get-official').addEventListener('click', () => bridge().OpenDownload(tool === 'antigravity' ? 'antigravity' : tool === 'claude' ? 'claude' : 'codex'));

// The QQ group's files carry both installers, for anyone who cannot reach
// the official sites.
$('get-group').addEventListener('click', () => {
  const qq = $('qq');
  qq.classList.remove('flash');
  void qq.offsetWidth;
  qq.classList.add('flash');
  const app = tool === 'antigravity' ? 'Antigravity' : tool === 'claude' ? 'Claude' : 'ChatGPT';
  showNotice('info', `打不开官网时，进 QQ 群在「群文件」里下载 ${app} 安装包：点下方「加入群聊」，或复制群号 ${$('version').dataset.qq || '1020015031'} 搜索加群。`);
});

removeButton.addEventListener('click', () => {
  if (busy) return;
  if (confirming !== 'remove') {
    askConfirm('remove');
    return;
  }
  cancelConfirm();
  run('正在移除…', '正在移除国产模型…', () => bridge().RemoveModels());
});

restoreButton.addEventListener('click', () => {
  if (busy) return;
  if (tool === 'antigravity') run('正在恢复…', '正在恢复 Antigravity 接入前设置…', () => bridge().RestoreAntigravity());
  else if (tool === 'claude') run('正在恢复…', '正在恢复 Claude 官方登录…', () => bridge().RestoreClaude());
  else run('正在恢复…', '正在恢复官方登录…', () => bridge().Restore());
});

$('copy-qq').addEventListener('click', async () => {
  if (await bridge().CopyGroupNumber()) {
    const feedback = $('qq-feedback');
    feedback.textContent = '已复制';
    clearTimeout(copyFeedbackTimer);
    copyFeedbackTimer = setTimeout(() => { feedback.textContent = ''; }, 1600);
  }
});

noticeAction.addEventListener('click', () => {
  if (noticeAction.dataset.action === 'open-api-keys') bridge().OpenAPIKeys();
  else bridge().OpenSite();
});
chineseButton.addEventListener('click', async () => {
  if (busy) return;
  cancelConfirm();
  render();
  setBusy(true);
  $('run-chinese-state').textContent = '正在中文化…';
  showNotice('info', '正在打开 PowerShell，请在该窗口查看完整过程。');
  try {
    showResult(await bridge().RunChinese());
  } catch {
    showNotice('error', '中文化未完成，请查看 PowerShell 窗口和运行记录。');
  } finally {
    $('run-chinese-state').textContent = '没梯子才用';
    setBusy(false);
    nextLink();
  }
});
$('join-qq').addEventListener('click', () => bridge().JoinGroup());
$('open-site').addEventListener('click', () => bridge().OpenSite());
$('open-api-keys').addEventListener('click', () => bridge().OpenAPIKeys());
$('quick-open').addEventListener('click', () => {
  if (!busy) void quickPicker?.open();
});

function syncUpdateButtons() {
  for (const button of [updateCheckButton, updateButton]) {
    button.disabled = !updateReady || busy || updateChecking;
  }
}

function showUpdateCheckNotice(tone, message) {
  updateCheckNotice.dataset.tone = tone;
  $('update-check-message').textContent = message;
  updateCheckNotice.hidden = false;
}

async function checkAssistantUpdate(app, manual = false) {
  if (!updateReady || updateChecking || !app) return;
  updateChecking = true;
  updateCheckNotice.hidden = true;
  syncUpdateButtons();
  if (manual) showUpdateCheckNotice('info', '检查中…');
  try {
    const version = await app.CheckAssistantUpdate();
    const current = $('version').textContent;
    if (version !== assistantUpdateVersion) {
      assistantUpdateDownloaded = false;
      updateButton.textContent = '更新并重启';
    }
    assistantUpdateVersion = version;
    $('assistant-update').hidden = !version;
    $('assistant-update-message').textContent = version ? `新版 ${version}` : '';
    if (version) {
      if (manual) showUpdateCheckNotice('info', `有新版 ${version}，点右上角「${updateButton.textContent}」。`);
    } else {
      if (manual) showUpdateCheckNotice('success', `已经是最新版 ${current}。`);
    }
  } catch (error) {
    if (manual) showUpdateCheckNotice('error', (typeof error === 'string' ? error : error?.message) || '检查更新失败，请稍后再试。');
  } finally {
    updateChecking = false;
    syncUpdateButtons();
  }
}

updateCheckButton.addEventListener('click', () => {
  if (!busy) void checkAssistantUpdate(bridge(), true);
});

updateButton.addEventListener('click', async () => {
  if (!updateReady || busy || updateChecking) return;
  updateCheckNotice.hidden = true;
  const message = $('assistant-update-message');
  let restarting = false;
  setBusy(true, '正在更新助手…');
  try {
    if (!assistantUpdateDownloaded) {
      message.textContent = '正在下载…';
      showNotice('info', '正在下载并校验 Windows 助手…');
      const error = await bridge().DownloadAssistantUpdate();
      if (error) throw new Error(error);
      assistantUpdateDownloaded = true;
    }
    if (queuedLinks.length) {
      message.textContent = '已下载';
      showNotice('info', '新版已下载。导入完成后点右上角「重启更新」。');
      updateButton.textContent = '重启更新';
      return;
    }
    message.textContent = '正在重启…';
    showNotice('info', '正在重启 Windows 助手…');
    const error = await bridge().RestartAssistantUpdate();
    if (error) throw new Error(error);
    restarting = true;
  } catch (error) {
    assistantUpdateDownloaded = false;
    message.textContent = '更新失败';
    showNotice('error', error.message || '助手更新失败，可以稍后重试。');
    updateButton.textContent = '重试更新';
  } finally {
    if (!restarting) {
      setBusy(false);
      nextLink();
    }
  }
});

window.addEventListener('focus', () => {
  fillFromClipboard();
  void refreshAntigravityStatus();
});
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'visible') fillFromClipboard();
});

async function start() {
  const app = await waitForBridge();
  if (!app) return;
  const info = await app.Info();
  $('version').textContent = info.version;
  $('version').dataset.qq = info.qq;
  const refresh = async () => {
    [state.status, state.image, state.models, state.claude, state.antigravity] =
      await Promise.all([app.Status(), app.ImageStatus(), app.ModelsStatus(), app.ClaudeStatus(), app.AntigravityStatus()]);
    render();
  };
  quickPicker = window.createQuickPicker(window.go.connect.QuickConnect, { refresh, onIdle: nextLink });
  await refresh();
  for (const [name, delay] of TAB_HINTS) setTimeout(() => hintTab(name), delay);
  let earlyEvents = [];
  window.runtime.EventsOn('import-link', (raw) => {
    if (earlyEvents) earlyEvents.push(raw);
    else enqueueLink(raw);
  });
  const links = [...(await app.TakeLaunchLinks() || []), ...earlyEvents];
  earlyEvents = null;
  if (links.length > 0) {
    links.forEach(enqueueLink);
  } else {
    await quickPicker.open(true);
  }
  // Restart must wait until website import links have reached the queue.
  updateReady = true;
  void checkAssistantUpdate(app);
}

void start();
