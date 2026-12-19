import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFile, readdir } from 'node:fs/promises'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const requiredChecks = ['Mac 国产模型导入门禁', '国产模型导入回归', '发布文件检查']
const publicRoot = fileURLToPath(new URL('../docs/public/', import.meta.url))
const recordFile = new URL('./tool-release-evidence.json', import.meta.url)
const initialVerifiedRecordHash = '2371919cc17af4d6ff3b8430d534d55e0909fe9ef4b438be2f2eb608b02d1be8'

async function fileHashes(root) {
  const files = {}
  async function walk(relative) {
    for (const entry of await readdir(join(root, relative), { withFileTypes: true })) {
      const path = `${relative}/${entry.name}`
      if (entry.isDirectory()) await walk(path)
      else if (entry.isFile()) files[path] = createHash('sha256').update(await readFile(join(root, path))).digest('hex')
      else throw new Error(`发布目录存在非普通文件：${path}`)
    }
  }
  await walk('install')
  await walk('download')
  files._headers = createHash('sha256').update(await readFile(join(root, '_headers'))).digest('hex')
  return files
}

export async function requireReleaseChecks(root = publicRoot, recordPath = recordFile) {
  const raw = await readFile(recordPath)
  const record = JSON.parse(raw)
  assert.equal(record.format, 1, '发布验证记录格式无效')
  assert.ok(record.mode === 'existing-release-initialization' ||
    (record.mode === 'verified-candidate' && /^[a-f0-9]{40}$/.test(record.candidate?.sha || '') &&
      record.candidate?.repository === 'youdaowudao/subdocs-tools'), '缺少有效候选验证记录')
  if (record.mode === 'existing-release-initialization') {
    assert.equal(createHash('sha256').update(raw).digest('hex'), initialVerifiedRecordHash, '既有正式成品的初始验证记录不能修改')
  }
  if (record.mode === 'verified-candidate') {
    assert.deepEqual(record.checkDetails?.map(check => check.name).sort(), [...requiredChecks].sort(), '缺少真实发布门禁检查详情')
    for (const check of record.checkDetails) assert.ok(Number.isSafeInteger(check.id) && check.sha === record.candidate.sha && check.status === 'completed' && check.conclusion === 'success', '发布门禁候选详情不一致')
    assert.ok(Array.isArray(record.platformTests) && (record.platformTests.length ? !record.noPublicTestsReason && record.platformTests.every(result => /^[a-f0-9]{40}$/.test(result.sha || '') && result.runs?.length && result.runs.every(run => run.conclusion === 'success' && Number.isSafeInteger(run.id) && Number.isSafeInteger(run.attempt))) : typeof record.noPublicTestsReason === 'string' && record.noPublicTestsReason.trim()), '缺少真实公开成品验收记录或无需公开平台测试的具体原因')
  }
  assert.deepEqual(Object.keys(record.checks).sort(), [...requiredChecks].sort(), '发布门禁记录不完整')
  for (const name of requiredChecks) assert.equal(record.checks[name], 'success', `发布门禁未通过：${name}`)
  const actual = await fileHashes(root)
  assert.deepEqual(actual, record.files, '发布目录文件与已验收成品摘要不一致')
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await requireReleaseChecks()
  console.log('正式工具发布文件与已验收成品摘要一致。')
}
