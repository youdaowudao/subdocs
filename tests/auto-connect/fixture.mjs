// Simulation only. No external API, production cookie, account or real key.
// Exercise a complete document navigation through the login return path.
import { afterLogin, beforeLogin, collect, returnURL } from './website.mjs'
const text = document.querySelector('#status')
const batch = !!document.querySelector('meta[name="desktop-test"]')
const returned = location.search === '?returned'
const start = location.hash
history.replaceState(null, '', location.pathname)
try {
  if (!returned) {
    const route = beforeLogin(sessionStorage, start, document.referrer)
    if (!route) throw Error('not a launch')
    location.replace('./auto-connect?returned')
  } else {
    const launch = afterLogin(sessionStorage)
    if (!launch?.automatic) throw Error('not a local launch')
    const { req } = launch
    const groups = req.apps.map((app, i) => ({app, id:i+1, name:'测试'.repeat(50)}))
      .filter(group => batch || req.apps.length !== 2 || group.app !== 'image')
    let created = 0
    const api = {
      loggedIn: true,
      async availableGroups(){return groups},
      importAppForGroup: group => group.app,
      async listAll(){return []},
      async createWithIdempotency({group_id, name}) {
        const app = groups.find(group => group.id === group_id).app
        created++
        return {key:{status:'active', name, group_id, key:('test-' + app).padEnd(128,'x')}}
      }
    }
    const items = await collect(launch,api)
    if (created !== groups.length) throw Error('unexpected selection')
    if (!batch && items[0].key) items[0].notice = 'INSUFFICIENT_BALANCE'
    const url = await returnURL(req,items)
    if (url.includes('test-')) throw Error('plaintext in URL')
    location.replace(url)
  }
} catch {
  text.textContent = '请从助手发起接入。'
}
