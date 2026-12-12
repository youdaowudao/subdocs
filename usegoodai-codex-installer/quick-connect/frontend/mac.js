'use strict';

// Launch Services may send the first URL before the web view has loaded.
async function start() {
  const app = window.go.main.App;
  const api = window.go.connect.QuickConnect;
  const queued = [];
  let active = '';
  const picker = window.createQuickPicker(api, {mac: true, onIdle: next});

  function legacyTarget() {
    const dialog = document.getElementById('legacy');
    dialog.returnValue = '';
    return new Promise(resolve => {
      dialog.addEventListener('close', () => resolve(dialog.returnValue), {once: true});
      dialog.showModal();
    });
  }

  async function next() {
    if (active || picker.working || !queued.length) return;
    active = queued.shift();
    try {
      const parsed = await app.ParseLink(active);
      if (!parsed.ok) {
        picker.setHint(parsed.result.message);
        return;
      }
      const target = parsed.needsTarget ? await legacyTarget() : parsed.app;
      if (!target) return;
      if (target === 'claude') {
        picker.setHint('Claude 一键导入仅支持 Windows。');
        return;
      }
      if (await picker.supply(target, parsed.key, parsed.name || '')) return;
      await picker.execute(() => api.ImportOne(target, parsed.key, parsed.name || ''), false);
    } catch {
      picker.setHint('链接未能导入，请重试。');
    } finally {
      active = '';
      void next();
    }
  }
  await picker.open();
  window.runtime.EventsOn('import-link', raw => {
    if (raw && raw !== active && !queued.includes(raw)) queued.push(raw);
    void next();
  });
  const links = await app.TakeLaunchLinks();
  for (const raw of links || []) {
    if (raw && raw !== active && !queued.includes(raw)) queued.push(raw);
  }
  void next();
}
void start();
