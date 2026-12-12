import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFile } from 'node:fs/promises'
import test from 'node:test'
import { inflateRawSync } from 'node:zlib'

const root = new URL('../', import.meta.url)
const limit = 25 * 1024 * 1024
const exeName = 'usegoodai-quick-connect-windows-x64.exe'
const zipName = 'usegoodai-quick-connect-mac-arm64.zip'
const product = 'UseGoodAI中转快速接入助手'

async function headerRules() {
  const text = await readFile(new URL('docs/public/_headers', root), 'utf8')
  const rules = new Map()
  let current
  for (const line of text.split('\n')) {
    if (!line.trim() || line.trimStart().startsWith('#')) continue
    if (!/^\s/.test(line)) {
      current = []
      rules.set(line.trim(), current)
    } else {
      current.push(line.trim())
    }
  }
  return rules
}

function readZip(data) {
  let end = data.length - 22
  while (end >= 0 && data.readUInt32LE(end) !== 0x06054b50) end--
  assert.ok(end >= 0, 'zip end record')
  const count = data.readUInt16LE(end + 10)
  let offset = data.readUInt32LE(end + 16)
  const entries = new Map()
  for (let i = 0; i < count; i++) {
    assert.equal(data.readUInt32LE(offset), 0x02014b50)
    const flags = data.readUInt16LE(offset + 8)
    const method = data.readUInt16LE(offset + 10)
    const compressedSize = data.readUInt32LE(offset + 20)
    const nameLength = data.readUInt16LE(offset + 28)
    const extraLength = data.readUInt16LE(offset + 30)
    const commentLength = data.readUInt16LE(offset + 32)
    const mode = data.readUInt32LE(offset + 38) >>> 16
    const local = data.readUInt32LE(offset + 42)
    const name = data.subarray(offset + 46, offset + 46 + nameLength).toString('utf8')
    const start = local + 30 + data.readUInt16LE(local + 26) + data.readUInt16LE(local + 28)
    const stored = data.subarray(start, start + compressedSize)
    entries.set(name, { flags, mode, body: method === 8 ? inflateRawSync(stored) : stored })
    offset += 46 + nameLength + extraLength + commentLength
  }
  return entries
}

test('download files carry Chinese attachment names without a duplicated Content-Disposition', async () => {
  const rules = await headerRules()
  const all = rules.get('/download/*')
  assert.ok(all, '/download/* rule')
  assert.ok(all.includes('Cache-Control: public, max-age=0, must-revalidate'))
  // Cloudflare joins the same header from two matching rules with a comma, so the
  // folder rule must not set Content-Disposition next to the per-file rules.
  assert.ok(!all.some((line) => /^content-disposition:/i.test(line)))
  for (const [file, extension] of [[exeName, 'exe'], [zipName, 'zip']]) {
    const lines = rules.get(`/download/${file}`)
    assert.ok(lines, file)
    const disposition = lines.find((line) => /^content-disposition:/i.test(line))
    assert.match(disposition, /^Content-Disposition: attachment;/)
    const encoded = disposition.match(/filename\*=UTF-8''([^;\s]+)/)[1]
    assert.equal(decodeURIComponent(encoded), `${product}.${extension}`)
  }
})

test('Windows download is the x64 GUI helper under 25 MiB', async () => {
  const data = await readFile(new URL(`docs/public/download/${exeName}`, root))
  assert.ok(data.length <= limit, `${data.length} bytes`)
  assert.equal(data.subarray(0, 2).toString('latin1'), 'MZ')
  const pe = data.readUInt32LE(0x3c)
  assert.equal(data.subarray(pe, pe + 4).toString('latin1'), 'PE\0\0')
  assert.equal(data.readUInt16LE(pe + 4), 0x8664)
  assert.equal(data.readUInt16LE(pe + 24 + 68), 2)
  assert.ok(data.includes(Buffer.from(product, 'utf16le')), 'version resource names the product')
  const helper = await readFile(new URL('usegoodai-codex-installer/quick-connect/connect/product.go', root), 'utf8')
  const version = helper.match(/\bVersion\s+=\s+"([\d.]+)"/)[1]
  assert.ok(data.includes(Buffer.from(version + '\0', 'utf16le')), 'version resource agrees with helper source')
  const upstream = await readFile(new URL('usegoodai-codex-installer/install/codex-models.ps1', root))
  const source = await readFile(new URL('usegoodai-codex-installer/codex-domestic-models/install/codex-models.ps1', root))
  const published = await readFile(new URL('docs/public/install/codex-models.ps1', root))
  assert.deepEqual(upstream, source)
  assert.deepEqual(upstream.subarray(0, 3), Buffer.from([0xef, 0xbb, 0xbf]))
  assert.deepEqual(published, upstream.subarray(3))
  assert.ok(data.includes(upstream), 'Windows assistant embeds the exact PowerShell installer')
})

test('Mac download is the zipped app with the published codex.sh', async () => {
  const data = await readFile(new URL(`docs/public/download/${zipName}`, root))
  assert.ok(data.length <= limit, `${data.length} bytes`)
  const entries = readZip(data)
  const prefix = `${product}.app/`
  for (const [name, entry] of entries) {
    assert.ok(name.startsWith(prefix), name)
    assert.ok(entry.flags & 0x800, `${name} is stored as UTF-8`)
  }
  const contents = `${prefix}Contents/`
  const installer = await readFile(new URL('docs/public/install/codex.sh', root))
  assert.deepEqual(entries.get(`${contents}Resources/install.sh`).body, installer)
  assert.deepEqual(
    entries.get(`${contents}Resources/antigravity.sh`).body,
    await readFile(new URL('docs/public/install/antigravity.sh', root)),
    'the Mac assistant and the standalone Antigravity command share the exact backend',
  )
  assert.match(entries.get(`${contents}Resources/run.command`).body.toString('utf8'), /install\.sh" --from-app\n/)
  const runner = entries.get(`${contents}Resources/run.command`).body
  assert.deepEqual(runner, await readFile(new URL('usegoodai-codex-installer/quick-connect/macapp/run.command', root)))
  assert.match(runner.toString('utf8'), /USEGOODAI_KEY="\$key" \/bin\/bash "\$resource_dir\/install\.sh"\n/)
  const plist = entries.get(`${contents}Info.plist`).body.toString('utf8')
  assert.match(plist, /<string>UseGoodAI中转快速接入助手<\/string>/)
  // The website's one import button opens usegoodai:// links on Mac too.
  assert.match(plist, /<key>CFBundleURLSchemes<\/key>\s*<array>\s*<string>usegoodai<\/string>\s*<\/array>/)
  const launcher = entries.get(`${contents}MacOS/launcher`)
  assert.equal(launcher.body.readUInt32LE(0), 0xfeedfacf)
  assert.equal(launcher.body.readUInt32LE(4), 0x0100000c)
  assert.ok(launcher.body.includes(Buffer.from('usegoodai-quick-connect/macapp')), 'link-aware launcher')
  for (const name of ['MacOS/launcher', 'Resources/install.sh', 'Resources/run.command']) {
    assert.equal(entries.get(contents + name).mode & 0o111, 0o111, `${name} is executable`)
  }
})

test('Windows update manifest matches the current standalone download', async () => {
  const manifestName = exeName.replace(/\.exe$/, '.json')
  const rules = await headerRules()
  const headers = rules.get('/download/' + manifestName)
  assert.ok(headers.includes('Cache-Control: no-store'))
  assert.ok(headers.includes('Content-Type: application/json; charset=utf-8'))
  const manifest = JSON.parse(await readFile(new URL('docs/public/download/' + manifestName, root), 'utf8'))
  const source = await readFile(new URL('usegoodai-codex-installer/quick-connect/connect/product.go', root), 'utf8')
  const version = source.match(/^\s*Version\s+=\s+"([\d.]+)"/m)[1]
  const program = await readFile(new URL('docs/public/download/' + exeName, root))
  assert.deepEqual(manifest, { version, size: program.length, sha256: createHash('sha256').update(program).digest('hex') })
})

test('tool-set download keeps Windows in one GUI and bundles the current image tool', async () => {
  const rules = await headerRules()
  const headers = rules.get('/download/usegoodai-tools.zip')
  assert.ok(headers.includes('Content-Type: application/zip'))
  const disposition = headers.find((line) => /^content-disposition:/i.test(line))
  const filename = decodeURIComponent(disposition.match(/filename\*=UTF-8''([^;\s]+)/)[1])
  assert.match(filename, /^中转站快速导入工具_\d{8}-\d{4}\.zip$/)

  const data = await readFile(new URL('docs/public/download/usegoodai-tools.zip', root))
  assert.ok(data.length <= limit, `${data.length} bytes`)
  const entries = readZip(data)
  const windowsFiles = [...entries.keys()].filter((name) => name.startsWith('Windows-x64/') && !name.endsWith('/'))
  assert.deepEqual(windowsFiles.sort(), [`Windows-x64/1.${product}.exe`, 'Windows-x64/使用说明.txt'].sort())
  const window = entries.get(`Windows-x64/1.${product}.exe`).body
  assert.deepEqual(window, await readFile(new URL(`docs/public/download/${exeName}`, root)))
  const imageVersion = JSON.parse(await readFile(new URL('docs/public/install/usegoodai-imagines-tool/latest.json', root), 'utf8')).version
  const release = `docs/public/install/usegoodai-imagines-tool/releases/v${imageVersion}/usegoodai-imagines-tool-v${imageVersion}`
  const nativeWindows = await readFile(new URL(`${release}-windows-amd64.exe`, root))
  assert.ok(window.includes(nativeWindows), 'the single Windows GUI embeds the current native image tool')

  const macApps = [...new Set([...entries.keys()].flatMap((name) => {
    const match = name.match(/^Mac-Apple芯片\/([^/]+\.app)\//)
    return match ? [match[1]] : []
  }))].sort()
  assert.deepEqual(macApps, [`1.${product}.app`, '2.UseGoodAI生图工具.app', '3.Codex国产模型导入.app'].sort())
  assert.deepEqual(
    entries.get(`Mac-Apple芯片/1.${product}.app/Contents/Resources/install.sh`).body,
    await readFile(new URL('docs/public/install/codex.sh', root)),
    'the bundled Mac assistant runs the published installer',
  )
  assert.deepEqual(
    entries.get(`Mac-Apple芯片/1.${product}.app/Contents/Resources/antigravity.sh`).body,
    await readFile(new URL('docs/public/install/antigravity.sh', root)),
    'the tool set carries the same Antigravity backend as the standalone download',
  )
  const nativeMac = await readFile(new URL(`${release}-darwin-arm64`, root))
  assert.deepEqual(entries.get('Mac-Apple芯片/2.UseGoodAI生图工具.app/Contents/Resources/tool').body, nativeMac)
  const helperSource = await readFile(new URL('usegoodai-codex-installer/quick-connect/connect/product.go', root), 'utf8')
  const helperVersion = helperSource.match(/MacVersion\s+=\s+"([\d.]+)"/)[1]
  for (const [app, version] of [[`1.${product}.app`, helperVersion], ['2.UseGoodAI生图工具.app', imageVersion]]) {
    const plist = entries.get(`Mac-Apple芯片/${app}/Contents/Info.plist`).body.toString('utf8')
    for (const field of ['CFBundleShortVersionString', 'CFBundleVersion']) {
      assert.match(plist, new RegExp(`<key>${field}</key>\\s*<string>${version.replaceAll('.', '\\.')}<\\/string>`))
    }
  }
  for (const app of macApps) {
    assert.equal(entries.get(`Mac-Apple芯片/${app}/Contents/MacOS/launcher`).mode & 0o111, 0o111)
  }
  // Each system folder carries its own short readme; nothing sits outside them.
  assert.equal(entries.has('使用说明.txt'), false)
  const macReadme = entries.get('Mac-Apple芯片/使用说明.txt').body.toString('utf8')
  for (const step of ['隐私与安全性', '仍要打开', `1.${product}`, '2.UseGoodAI生图工具', '3.Codex国产模型导入']) assert.ok(macReadme.includes(step), step)
  const windowsReadme = entries.get('Windows-x64/使用说明.txt').body.toString('utf8')
  for (const step of ['仍要运行', `1.${product}`, '一键导入 Codex', '打开中转站 API 密钥页', '「手动粘贴 Key」', '「一键连接」', '「生图工具」', '「国产模型」', '「一键中文化」']) assert.ok(windowsReadme.includes(step), step)
  assert.ok(![...entries.keys()].some((name) => /SHA256SUMS|来源记录/.test(name)))
})

test('previous stable tool set and helper stay downloadable beside the current ones', async () => {
  const rules = await headerRules()
  const attachment = (path) => {
    const lines = rules.get(path)
    assert.ok(lines, path)
    const disposition = lines.find((line) => /^content-disposition:/i.test(line))
    return decodeURIComponent(disposition.match(/filename\*=UTF-8''([^;\s]+)/)[1])
  }
  assert.ok(rules.get('/download/previous/usegoodai-tools.zip').includes('Content-Type: application/zip'))
  const zipFile = attachment('/download/previous/usegoodai-tools.zip')
  const stamp = zipFile.match(/^中转站快速导入工具_(\d{8}-\d{4})\.zip$/)?.[1]
  assert.ok(stamp, zipFile)
  assert.notEqual(zipFile, attachment('/download/usegoodai-tools.zip'))
  assert.equal(attachment(`/download/previous/${exeName}`), `${product}_${stamp}.exe`)

  const data = await readFile(new URL('docs/public/download/previous/usegoodai-tools.zip', root))
  assert.ok(data.length <= limit, `${data.length} bytes`)
  const entries = readZip(data)
  const window = entries.get(`Windows-x64/1.${product}.exe`).body
  assert.deepEqual(window, await readFile(new URL(`docs/public/download/previous/${exeName}`, root)))
  // Preserve the exact last public 20261208-1902 release for rollback.
  const sha256 = (body) => createHash('sha256').update(body).digest('hex')
  assert.equal(stamp, '20261208-1902')
  assert.equal(sha256(data), '6104cca72b5b69249d75e3818f04c6657d9bd730c9ce98526d313da050f846b0')
  assert.equal(sha256(window), 'e3ce3b78e654ef40a66f11fb7f74b0cecaddf03983d552ccafc9bae110bbccf1')
  assert.equal(
    sha256(entries.get('Mac-Apple芯片/2.UseGoodAI生图工具.app/Contents/Resources/tool').body),
    '6a2532dcc5da0651029316dfb1ce0eeabdfadca7b3ac0efec1f35a451b1d820a',
  )
  for (const system of ['Mac-Apple芯片', 'Windows-x64']) {
    assert.ok(entries.has(system + '/使用说明.txt'))
  }
})


test('Mac domestic model app and all published scripts match the source release version', async () => {
  const archive = await readFile(new URL('docs/public/download/usegoodai-tools.zip', root))
  const entries = readZip(archive)
  const prefix = 'Mac-Apple芯片/3.Codex国产模型导入.app/Contents/'
  const path = prefix + 'Resources/install.sh'
  const version = (await readFile(new URL('usegoodai-codex-installer/codex-domestic-models/VERSION', root), 'utf8')).trim()
  assert.match(version, /^\d+\.\d+\.\d+$/)
  const published = await readFile(new URL('docs/public/install/codex-models.sh', root))
  assert.deepEqual(entries.get(path).body, published)
  for (const script of [
    'usegoodai-codex-installer/codex-domestic-models/install/codex-models.sh',
    'usegoodai-codex-installer/install/codex-models.sh',
  ]) {
    assert.deepEqual(published, await readFile(new URL(script, root)), script)
  }
  assert.ok(published.toString('utf8').startsWith(`#!/bin/sh\n# UseGoodAI codex-models version: ${version}\n`))
  const plist = entries.get(prefix + 'Info.plist').body.toString('utf8')
  for (const key of ['CFBundleShortVersionString', 'CFBundleVersion']) {
    const value = plist.match(new RegExp(`<key>${key}</key>\\s*<string>([^<]+)</string>`))?.[1]
    assert.equal(value, version, key)
  }
  assert.equal(entries.get(path).mode & 0o111, 0o111)
})
