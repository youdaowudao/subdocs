import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'

test('Claude Desktop documents the installer entry', async () => {
  const desktop = await readFile(new URL('../docs/claude/desktop.md', import.meta.url), 'utf8')
  assert.match(desktop, /irm https:\/\/docs\.usegoodai\.com\/install\/claude\.ps1 \| iex/)
})

test('quick start publishes both one-click restore commands', async () => {
  const quickStart = await readFile(new URL('../docs/quick-start.md', import.meta.url), 'utf8')

  assert.match(
    quickStart,
    /irm https:\/\/docs\.usegoodai\.com\/install\/codex-restore\.ps1 \| iex/,
  )
  assert.match(
    quickStart,
    /curl -fsSL https:\/\/docs\.usegoodai\.com\/install\/codex-restore\.sh \| bash/,
  )
})
