'use strict';

// The same picker is the Mac window and the Windows quick-connect dialog.
// Keys supplied explicitly live only in a password input until submission.
window.createQuickPicker = function createQuickPicker(api, { mac = false, refresh = () => {}, onIdle = () => {} } = {}) {
  const names = { codex: 'Codex', image: '生图工具', claude: 'Claude', antigravity: 'Antigravity', models: '国产模型' };
  const pane = document.createElement(mac ? 'main' : 'dialog');
  pane.id = 'quick-picker';
  pane.className = 'quick-pane' + (mac ? ' quick-mac' : '');
  pane.setAttribute('aria-labelledby', 'quick-title');
  pane.innerHTML = `
    <header class="quick-header">
      <img src="logo.png" alt="" width="34" height="34">
      <h2 id="quick-title">一键接入</h2>
      <button type="button" class="quick-close" aria-label="关闭" title="关闭">×</button>
    </header>
    <div id="quick-total" role="status" aria-live="polite" hidden></div>
    <section id="quick-rows" aria-label="选择接入项目"></section>
    <div id="quick-extras">
      <p id="quick-hint" role="status" hidden></p>
      <button type="button" id="quick-copy" hidden>复制链接</button>
    </div>
    <button type="button" id="quick-submit">接入</button>
  `;
  document.body.append(pane);
  const find = selector => pane.querySelector(selector);
  const list = find('#quick-rows');
  const submit = find('#quick-submit');
  const heading = find('#quick-total');
  const closeButton = find('.quick-close');
  const hint = find('#quick-hint');
  const copy = find('#quick-copy');
  closeButton.hidden = mac;
  let view = { rows: [] };
  let working = false;
  let submitted = false;
  let signature = '';
  let dismissed = '';
  let generation = 0;
  const opened = () => mac || pane.open;
  const setHint = message => { hint.textContent = message; hint.hidden = !message; };
  const fingerprint = rows => rows.map(r => r.app + (r.ready ? '+' : r.available ? '?' : '-')).join(',');
  const selected = () => Array.from(list.querySelectorAll('input[type=checkbox]:checked'), box => box.value);
  const pending = () => view.rows.some(r => r.waiting && r.app !== 'models');
  const done = () => view.rows.filter(r => r.imported).length;
  function syncButton() {
    const count = selected().length;
    const failed = view.rows.some(row => row.selected && row.message && !row.waiting);
    submit.textContent = working ? '正在接入…' : !count && done() ? '完成' : failed || view.website ? '重试' : '接入';
    submit.disabled = working || (!count && !done());
  }

  function setWorking(on) {
    working = on;
    pane.setAttribute('aria-busy', String(on));
    for (const el of pane.querySelectorAll('button,input')) el.disabled = on || el.dataset.unavailable === 'yes';
    syncButton();
  }

  function rowFor(row) {
    const line = document.createElement('div');
    line.className = 'quick-row';
    line.dataset.app = row.app;
    const name = names[row.app];
    line.innerHTML = `<div class="quick-line">
      <label><input type="checkbox"><span class="quick-box"></span><strong></strong></label>
      <span class="quick-state"></span>
      <button type="button" class="quick-edit" title="粘贴密钥">
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 5h3a2 2 0 0 1 2 2v13H4V7a2 2 0 0 1 2-2h3"/><rect x="9" y="3" width="6" height="5" rx="1"/><path d="M9 12h6M9 16h4"/></svg>
      </button>
      <button type="button" class="quick-download">下载</button>
    </div>
    <p class="quick-detail" hidden></p>
    <input class="quick-key" type="password" autocomplete="off" spellcheck="false" hidden>`;
    const checkbox = line.querySelector('input');
    const key = line.querySelector('.quick-key');
    const edit = line.querySelector('.quick-edit');
    const download = line.querySelector('.quick-download');
    const detail = line.querySelector('.quick-detail');
    const status = line.querySelector('.quick-state');
    const available = row.available || row.selected || row.imported;
    checkbox.value = row.app;
    checkbox.checked = row.selected;
    checkbox.dataset.unavailable = available ? 'no' : 'yes';
    checkbox.disabled = !available;
    line.querySelector('strong').textContent = name;
    key.setAttribute('aria-label', '粘贴' + name + '密钥');
    key.placeholder = '粘贴' + name + '密钥';
    edit.setAttribute('aria-label', '填写' + name + '密钥');
    edit.hidden = row.app === 'models' || !available;
    if (row.editKey) key.hidden = false;
    edit.setAttribute('aria-expanded', String(!key.hidden));
    download.setAttribute('aria-label', '下载' + (row.app === 'image' || row.app === 'models' ? 'Codex' : name));
    download.hidden = !!available;
    download.onclick = () => api.Download(row.app);
    if (mac && row.canUpdate) {
      download.classList.add('quick-update');
      download.hidden = !!view.website && pending();
      download.textContent = '更新';
      download.setAttribute('aria-label', '更新生图工具');
      download.onclick = async () => {
        if (working) return;
        setWorking(true);
        submit.textContent = '正在更新…';
        try {
          const version = await api.UpdateImage();
          download.remove();
          setHint('生图工具已更新到 V' + version + '。');
        } catch (error) {
          setHint(typeof error === 'string' ? error : '生图工具更新失败，请重试。');
        } finally {
          setWorking(false);
          onIdle();
        }
      };
    }
    line.dataset.ready = row.ready ? 'yes' : 'no';
    status.textContent = row.imported ? '✓ 已导入' : row.waiting ? '等待中' : row.message ? '未完成' : row.ready ? '已接入' : '';
    if (row.message) {
      detail.hidden = false;
      detail.textContent = row.message;
      if (!row.imported) line.classList.add('quick-failed');
    }
    checkbox.onchange = () => {
      if (!checkbox.checked) { key.hidden = true; key.value = ''; edit.setAttribute('aria-expanded', 'false'); }
      if (view.website) cancelWaiting();
      syncButton();
    };
    edit.onclick = () => {
      key.hidden = !key.hidden;
      edit.setAttribute('aria-expanded', String(!key.hidden));
      if (key.hidden) { key.value = ''; return; }
      checkbox.checked = true;
      if (view.website) cancelWaiting();
      syncButton();
      key.focus();
      key.scrollIntoView({block:'nearest'});
    };
    key.onkeydown = event => {
      if (event.key === 'Enter' && !event.isComposing) { event.preventDefault(); submit.click(); }
    };
    return line;
  }

  function render(next) {
    view = next;
    list.replaceChildren(...view.rows.map(rowFor));
    const count = done();
    const unfinished = view.rows.filter(r => r.selected).length;
    heading.dataset.complete = String(!unfinished);
    heading.textContent = !count ? '' : unfinished ? '已导入 ' + count + ' 项，' + unfinished + ' 项未完成' : '✓ 导入成功';
    heading.hidden = !count;
    copy.hidden = !view.website;
    copy.textContent = '复制链接';
    const missing = view.rows.filter(row => row.waiting && row.app !== 'models').map(row => names[row.app]);
    setHint(view.website === 'keys' && missing.length
      ? '还缺' + missing.join('、') + '。' + view.note
      : view.note || (view.website === 'auto' ? '正在等待浏览器返回密钥…' : ''));
    setWorking(working);
    if (count) list.scrollTop = 0;
  }
  function cancelWaiting() {
    generation++;
    view.website = '';
    for (const row of view.rows) {
      if (!row.waiting) continue;
      row.waiting = false;
      list.querySelector('[data-app="' + row.app + '"] .quick-state').textContent = '';
    }
    copy.hidden = true;
    const update = find('.quick-update');
    if (update) update.hidden = false;
    setHint('');
    void api.CancelWebsite();
  }
  async function open(automatic = false) {
    if (working || (!mac && pane.open)) return;
    const token = ++generation;
    const next = await api.Choices();
    if (token !== generation) return;
    submitted = false;
    signature = fingerprint(next.rows);
    try { dismissed = localStorage.getItem('quick-dismissed') || ''; } catch {}
    if (automatic && (!next.rows.some(r => r.selected) || signature === dismissed)) {
      if (signature !== dismissed) remember('');
      return;
    }
    render(next);
    if (!mac) pane.showModal();
    submit.focus({preventScroll:true});
  }
  function remember(value) {
    dismissed = value;
    try { localStorage.setItem('quick-dismissed', value); } catch {}
  }
  async function close(dismiss = true) {
    if (working) return;
    generation++;
    if (mac) {
      if (done()) await open();
      return;
    }
    if (dismiss) remember(done() ? '' : signature);
    pane.close();
    list.replaceChildren();
    await api.Cancel();
    await refresh();
  }
  async function execute(action, openWebsite) {
    if (working) return;
    const token = ++generation;
    submitted = true;
    setWorking(true);
    setHint('');
    try {
      const next = await action();
      if (!next?.rows || token !== generation) return;
      render(next);
      if (openWebsite && pending()) {
        setHint('即将打开浏览器获取密钥…');
        await new Promise(resolve => setTimeout(resolve, 350));
        const result = await api.Website();
        if (token === generation) render(result);
      }
    } catch {
      setHint('接入未完成，请重试。');
    } finally {
      if (token === generation) setWorking(false);
      onIdle();
    }
  }
  submit.onclick = async () => {
    if (working) return;
    const picks = selected();
    if (!picks.length) { if (done()) await close(); return; }
    const keys = {};
    for (const app of picks) {
      const input = list.querySelector('[data-app="' + app + '"] .quick-key');
      if (!input.hidden) keys[app] = input.value.trim();
    }
    await execute(() => api.Run(picks, keys), true);
  };
  pane.addEventListener('cancel', event => { event.preventDefault(); void close(); });
  closeButton.onclick = close;
  copy.onclick = async () => { copy.textContent = (await api.CopyLink()) ? '已复制' : '复制失败'; };
  window.runtime.EventsOn('quick-result', result => {
    if (!submitted || !opened()) return;
    generation++;
    working = false;
    render(result);
    onIdle();
  });
  async function supply(app, key, name) {
    if (!submitted || !opened() || !view.rows.some(row => row.app === app)) return false;
    await execute(() => api.Supply(app, key, name), false);
    return true;
  }
  return { open, opened, close, supply, render, setHint, execute, get working() {return working;} };
};
