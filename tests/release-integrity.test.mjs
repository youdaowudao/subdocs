import assert from 'node:assert/strict'
import { mkdtemp, mkdir, readFile, writeFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { createHash } from 'node:crypto'
import test from 'node:test'
import { requireReleaseChecks } from '../scripts/require-release-checks.mjs'

test('the current published files match the verified release record', async () => {
  await requireReleaseChecks()
})

test('a changed, extra or missing published file and a failing check prevent release', async () => {
  const directory = await mkdtemp(join(tmpdir(), 'tool-release-integrity-'))
  try {
    const root = join(directory, 'public')
    await mkdir(join(root, 'install'), { recursive: true })
    await mkdir(join(root, 'download'))
    const paths = ['install/test.sh', 'download/test.zip', '_headers']
    const record = JSON.parse(await readFile(new URL('../scripts/tool-release-evidence.json', import.meta.url), 'utf8'))
    record.mode = 'verified-candidate'
    record.candidate = { repository: 'youdaowudao/subdocs-tools', sha: 'a'.repeat(40) }
    record.checkDetails = Object.keys(record.checks).map((name, index) => ({ name, id: index + 1, sha: record.candidate.sha, status: 'completed', conclusion: 'success' }))
    record.platformTests = [{ sha: 'b'.repeat(40), runs: [{ id: 1, attempt: 1, conclusion: 'success' }] }]
    record.files = {}
    for (const path of paths) {
      await writeFile(join(root, path), path)
      record.files[path] = createHash('sha256').update(path).digest('hex')
    }
    const recordPath = join(directory, 'record.json')
    const save = () => writeFile(recordPath, JSON.stringify(record))
    await save()
    await requireReleaseChecks(root, recordPath)
    await writeFile(join(root, paths[0]), 'changed')
    await assert.rejects(requireReleaseChecks(root, recordPath), /摘要不一致/)
    await writeFile(join(root, paths[0]), paths[0])
    await writeFile(join(root, 'install/extra.sh'), 'extra')
    await assert.rejects(requireReleaseChecks(root, recordPath), /摘要不一致/)
    await rm(join(root, 'install/extra.sh'))
    record.checks['发布文件检查'] = 'failure'
    await save()
    await assert.rejects(requireReleaseChecks(root, recordPath), /门禁未通过/)
  } finally {
    await rm(directory, { recursive: true, force: true })
  }
})
