import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const source = readFileSync(new URL('../docs/images/params.md', import.meta.url), 'utf8')

const modelSections = [
  {
    heading: '## GPT Image 2.6 {#gpt-image-2-6}',
    required: ['`size`、`quality` 和 `output_format`', '| 3:4 |', '`768x1024`', '`xhigh`', '`max`'],
  },
  {
    heading: '## GPT Image 2',
    required: ['`low`、`medium`、`high`、`auto`'],
  },
  {
    heading: '## GPT Image 1K TH',
    required: ['`1024x1024`', '`low` 或 `high`'],
  },
  {
    heading: '## Grok Imagine Image 2.0 {#grok-imagine}',
    required: ['`grok-imagine-image-2.0`', '`size`', '`aspect_ratio`', '`1K`、`2K`、`4K`', '`low`、`medium`、`high`', '`image[]`', '每次请求填 `1`', '默认不传尺寸、比例和质量', '明确指定', '上游'],
  },
  {
    heading: '## Nano Banana 的 Gemini 原生异步 {#nano-banana-async}',
    required: ['`nano-banana-2.1`', '`nano-banana-3`', '`imageConfig.imageSize`', '`imageConfig.aspectRatio`', '`imageConfig.background`', '`1K`、`2K`、`4K`、`8K`', '`image/png`', '`image/jpeg`'],
  },
]

function sectionContent(heading) {
  const start = source.indexOf(`${heading}\n`)
  assert.notEqual(start, -1, `missing model section: ${heading}`)
  const contentStart = start + heading.length
  const next = source.indexOf('\n## ', contentStart)
  return source.slice(contentStart, next === -1 ? undefined : next)
}

test('gives every image model its own top-level section on the params page', () => {
  for (const modelSection of modelSections) {
    const content = sectionContent(modelSection.heading)
    for (const required of modelSection.required) {
      assert.ok(content.includes(required), `${modelSection.heading} missing ${required}`)
    }
  }
})

test('keeps the three wide reference tables inside their own scrollable regions', () => {
  const wrappers = [...source.matchAll(/<div [^>]*style="overflow-x: auto"[^>]*>\n\n(\|.*?)(?:\n\n<\/div>)/gs)]
  assert.deepEqual(wrappers.map(match => match[1].split('\n')[0]), [
    '| 模型 | 文生图 | 参考图和修图 | 尺寸参数 |',
    '| 字段 | 写法 |',
    '| API 参数 | 原生工具参数 | 填写方法 |',
  ])
  assert.match(wrappers[1][1], /imageConfig\.imageSize/)
})

test('lists every model endpoint in one table', () => {
  const content = sectionContent('## 接口和鉴权')
  const endpointTable = content.split('</div>')[0]
  for (const model of [
    'gpt-image-2.6-flare',
    'gpt-image-2.6-sunburst',
    'gpt-image-2.5-flare',
    'gpt-image-2.5-sunburst',
    'gpt-image-2',
    'gpt-image-1k-th',
    'grok-imagine-image-2.0',
  ]) {
    assert.ok(endpointTable.includes(`| \`${model}\` |`), `missing endpoint row: ${model}`)
  }
  const bananaRow = content.split('\n').find(line => line.startsWith('| `nano-banana-2`')) ?? ''
  for (const model of ['nano-banana-2', 'nano-banana-2.1', 'nano-banana-3', 'nano-banana-pro']) {
    assert.ok(bananaRow.includes(`\`${model}\``), `missing ${model} in the native async row: ${bananaRow}`)
  }
  assert.match(bananaRow, /\]\(#nano-banana-async\)/)
  assert.doesNotMatch(content, /gpt-image-2-adobe/)
  assert.match(content, /Authorization: Bearer <API_KEY>/)
  assert.match(content, /`image\[\]`/)
})
