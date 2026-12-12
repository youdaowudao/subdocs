// First-party site integration contract. The embedding web app supplies its
// existing authenticated API client and group mapper. This module has no
// account, token or endpoint settings of its own.
const utf8 = new TextEncoder()
const decode = text => Uint8Array.from(atob(text.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0))
const encode = bytes => btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
const keyFormat = /^[A-Za-z0-9_-]{16,128}$/
const types = new Set(['codex', 'image', 'claude', 'antigravity'])

export function readRequest(fragment, referrer, now = Date.now()) {
  if (!/^#[A-Za-z0-9_-]{1,1500}$/.test(fragment)) return null
  try {
    const req = JSON.parse(new TextDecoder().decode(decode(fragment.slice(1))))
    if (req.v !== 1 || !Number.isInteger(req.port) || req.port < 1024 || req.port > 65535 ||
        typeof req.id !== 'string' || typeof req.public !== 'string' ||
        !/^[A-Za-z0-9_-]{43}$/.test(req.id) || !/^[A-Za-z0-9_-]{87}$/.test(req.public) ||
        !Number.isSafeInteger(req.expires) || req.expires <= now || req.expires > now + 31 * 60 * 1000 ||
        !Array.isArray(req.apps) || !req.apps.length || req.apps.length > 4 ||
        req.apps.some(app => typeof app !== 'string' || !/^[a-z]{1,32}$/.test(app)) || new Set(req.apps).size !== req.apps.length) return null
    if (Object.keys(req).some(key => !['v','id','public','port','expires','apps'].includes(key))) return null
    const origin = 'http://127.0.0.1:' + req.port
    return { req, automatic: referrer === origin + '/' }
  } catch { return null }
}

// Only the public launch request crosses an ordinary login/registration
// redirect, in this tab. Never put a credential or account in storage. Login
// carries only the relative return path /auto-connect.
const pending = 'usegoodai:auto-connect:pending'
export function beforeLogin(storage, fragment, referrer) {
  storage.removeItem(pending)
  const request = readRequest(fragment, referrer)
  if (!request) return null
  storage.setItem(pending, JSON.stringify({ fragment, automatic: request.automatic }))
  return '/auto-connect'
}

export function afterLogin(storage) {
  const saved = storage.getItem(pending)
  storage.removeItem(pending)
  try {
    const data = JSON.parse(saved)
    const request = readRequest(data?.fragment, '')
    if (request) request.automatic = data.automatic === true
    return request
  } catch { return null }
}

// Prove possession of the current launch link. This does not sign the reply
// on behalf of the website. No plaintext credential is placed in a URL.
export async function returnURL(req, items) {
  if (req.expires <= Date.now()) throw Error('EXPIRED')
  const algorithm = { name: 'ECDH', namedCurve: 'P-256' }
  const site = await crypto.subtle.generateKey(algorithm, false, ['deriveBits'])
  const peer = await crypto.subtle.importKey('raw', decode(req.public), algorithm, false, [])
  const raw = await crypto.subtle.deriveBits({ name: 'ECDH', public: peer }, site.privateKey, 256)
  const digest = await crypto.subtle.digest('SHA-256', new Uint8Array([...new Uint8Array(raw), ...utf8.encode(req.id)]))
  const key = await crypto.subtle.importKey('raw', digest, 'AES-GCM', false, ['encrypt'])
  const iv = crypto.getRandomValues(new Uint8Array(12))
  const additionalData = utf8.encode('usegoodai:1:' + req.port + ':' + req.id)
  const body = utf8.encode(JSON.stringify({ v: 1, port: req.port, id: req.id, items }))
  const sealed = await crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData }, key, body)
  const pub = await crypto.subtle.exportKey('raw', site.publicKey)
  const result = encode(new Uint8Array([...new Uint8Array(pub), ...iv, ...new Uint8Array(sealed)]))
  if (result.length > 32768) throw Error('TOO_LARGE')
  return 'http://127.0.0.1:' + req.port + '/return#' + result
}

function reusable(key, group, now) {
  return key.group_id === group.id && !key.deleted_at &&
    (key.status === 'active' || key.status === 'quota_exhausted') &&
    (!key.expires_at || Date.parse(key.expires_at) > now)
}

async function resolveKey(api, req, app, group) {
  const select = async () => {
    const keys = await api.listAll(group.id)
    return keys.filter(k => reusable(k, group, Date.now()))
      .sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at) || b.id - a.id)[0]
  }
  const findOrCreate = async () => {
    const previous = await select()
    if (previous) return previous
    const id = ['auto', req.id, app, group.id].join('-')
    for (let attempt = 0; attempt < 2; attempt++) {
      if (req.expires <= Date.now()) throw Error('EXPIRED')
      try {
        const result = await api.createWithIdempotency({ group_id: group.id, name: group.name }, id)
        if (!result.replayed && reusable(result.key, group, Date.now()) && keyFormat.test(result.key.key)) return result.key
      } catch (error) {
        if (!api.isNetworkError(error)) throw Error('CREATE_FAILED')
      }
      const created = await select()
      if (created) return created
    }
    throw Error('CREATE_FAILED')
  }
  // Reuse the site's group lock. Look up inside the lock so a second
  // tab sees a key created by the first one.
  const key = api.withGroupLock ? await api.withGroupLock(group.id, findOrCreate) : await findOrCreate()
  if (typeof key.key !== 'string' || !keyFormat.test(key.key)) return { app, error: 'NO_KEY' }
  const item = { app, name: String(key.name || group.name).slice(0, 100), key: key.key }
  if (key.status === 'quota_exhausted') item.notice = 'API_KEY_QUOTA_EXHAUSTED'
  else if (api.balance === 0) item.notice = 'INSUFFICIENT_BALANCE'
  return item
}

// Called by the site only after its ordinary login and return route.
// If the browser omitted the local origin, keep the single "交给助手" action.
export async function collect(request, api, clicked = false) {
  if (!request || (!request.automatic && !clicked) || !api.loggedIn) return null
  const { req } = request
  if (req.expires <= Date.now()) return null
  await crypto.subtle.importKey('raw', decode(req.public), {name: 'ECDH', namedCurve: 'P-256'}, false, [])
  let groups
  try { groups = await api.availableGroups() }
  catch { return req.apps.map(app => ({ app, error: 'OFFLINE' })) }
  return Promise.all(req.apps.map(async app => {
    if (!types.has(app)) return { app, error: 'UNSUPPORTED' }
    try {
      const group = groups.find(g => api.importAppForGroup(g) === app)
      if (!group) return { app, error: 'NO_GROUP' }
      return await resolveKey(api, req, app, group)
    } catch (error) {
      return { app, error: error.message === 'CREATE_FAILED' ? 'CREATE_FAILED' : 'OFFLINE' }
    }
  }))
}
