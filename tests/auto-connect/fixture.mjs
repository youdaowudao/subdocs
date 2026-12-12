// Only synthetic fixtures. Never load cookies, sessions or production data.
import { readRequest, returnURL } from './website.mjs'
const text = document.querySelector('#status')
const request = readRequest(location.hash, document.referrer)
history.replaceState(null, '', location.pathname)
if (!request?.automatic) {
  text.textContent = '请从助手发起接入。'
} else {
  const { req } = request
  const items = req.apps.map((app, i) => {
    if (req.apps.length === 2 && app === 'image') return { app, error: 'NO_GROUP' }
    return { app, key: ('test-' + app).padEnd(128, 'x'), name: '测试'.repeat(50), notice: i === 0 ? 'INSUFFICIENT_BALANCE' : '' }
  })
  try {
    const url = await returnURL(req, items)
    if (url.includes('test-')) throw Error('plaintext in URL')
    location.replace(url)
  } catch {
    text.textContent = '模拟交接失败。'
  }
}
