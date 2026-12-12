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
    required: ['`grok-imagine-image-2.0`', '`size`', '`aspect_ratio`', '`1K`、`2K`、`4K`', '`low`、`medium`、`high`', '`image[]`', '每次请求填 `1`', '1 至 9 张'],
  },
  {
    heading: '## Nano Banana 2、2.1、3 和 Nano Banana Pro {#nano-banana-2-和-nano-banana-pro}',
    required: ['`nano-banana-2.1`', '`nano-banana-3`', '透明 PNG', '`response_format.image_size`','`512`、`1K`、`2K`、`4K`', '`1K`、`2K`、`4K`', '`1:4`、`4:1`', '`1024x1024`'],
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

test('lists every model endpoint in one table', () => {
  const content = sectionContent('## 接口和鉴权')
  for (const model of [
    'gpt-image-2.6-flare',
    'gpt-image-2.6-sunburst',
    'gpt-image-2.5-flare',
    'gpt-image-2.5-sunburst',
    'gpt-image-2',
    'gpt-image-1k-th',
    'grok-imagine-image-2.0',
    'nano-banana-2',
    'nano-banana-2.1',
    'nano-banana-3',
    'nano-banana-pro',
  ]) {
    assert.ok(content.includes(`| \`${model}\` |`), `missing endpoint row: ${model}`)
  }
  assert.doesNotMatch(content, /gpt-image-2-adobe/)
  assert.match(content, /Authorization: Bearer <API_KEY>/)
  assert.match(content, /`image\[\]`/)
})
