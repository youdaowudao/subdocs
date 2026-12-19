import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

import {
  EXCHANGE_RATE,
  IMAGE_GROUP,
  IMAGE_MODELS,
  MODEL_CATEGORIES,
  TEXT_GROUPS,
  VIDEO_MODELS,
  calculateImagePriceCny,
  calculateTextPrice,
  formatCny,
  formatVideoCny,
  videoExampleCny,
  getTextModelsForGroup,
  getEquivalentDiscount,
  getSavingsPercent,
} from '../docs/.vitepress/theme/components/model-pricing-data.mjs'

const pricingComponentSource = readFileSync(
  new URL('../docs/.vitepress/theme/components/ModelPricing.vue', import.meta.url),
  'utf8',
)
const modelsDocSource = readFileSync(new URL('../docs/models.md', import.meta.url), 'utf8')
const vitepressConfigSource = readFileSync(new URL('../docs/.vitepress/config.mts', import.meta.url), 'utf8')

const isClose = (actual, expected) => Math.abs(actual - expected) < 1e-12

test('includes the updated text pricing groups in order', () => {
  assert.deepEqual(
    TEXT_GROUPS.map(({ id, name, multiplier }) => ({ id, name, multiplier })),
    [
      { id: 'pro-plus', name: 'GPT Plus 特惠分组（最近不稳定）', multiplier: 0.095 },
      { id: 'gpt-0.18', name: 'GPT Pro / Plus 混池分组', multiplier: 0.145 },
      { id: 'gpt-astra-0.18', name: 'GPT 6.3 Astra 分组0.18', multiplier: 0.18 },
      { id: 'full', name: 'GPT 正价 Pro 满血分组', multiplier: 0.26 },
      { id: 'gpt-0.35', name: 'GPT VIP 分组', multiplier: 0.35 },
      { id: 'gpt-ultrafast', name: 'GPT UltraFast 分组', multiplier: 0.55 },
      { id: 'anthropic-main', name: 'Anthropic 低价分组1M上下文 缓存高', multiplier: 0.16 },
      { id: 'anthropic-0.49', name: '主力分组', multiplier: 0.55 },
      { id: 'anthropic-max', name: 'CC MAX 满血版本', multiplier: 1.5 },
      { id: 'anthropic-max-external', name: 'CC MAX 外接分组', multiplier: 1.5 },
      { id: 'grok-free', name: 'free号池', multiplier: 0.1 },
      { id: 'grok-4.5', name: 'heavy号池', multiplier: 0.3 },
      { id: 'gemini-antigravity', name: 'Gemini 分组（反重力 Antigravity 反代，不稳定待维修）', multiplier: 1 },
      { id: 'gemini-per-request', name: 'gemini按次', multiplier: 1 },
      { id: 'deepseek', name: 'DeepSeek 分组', multiplier: 0.45 },
      { id: 'domestic', name: '国产之光', multiplier: 0.45 },
      { id: 'qwen', name: 'Qwen 千问分组', multiplier: 0.45 },
      { id: 'kimi', name: 'Kimi 分组', multiplier: 0.45 },
      { id: 'minimax', name: 'MiniMax 分组', multiplier: 0.45 },
      { id: 'mimo', name: '小米 MiMo 分组', multiplier: 0.45 },
      { id: 'hunyuan', name: '腾讯混元分组', multiplier: 0.45 },
    ],
  )
})

test('keeps the model category tabs in the requested order', () => {
  assert.deepEqual(
    MODEL_CATEGORIES.map(({ id, name, kind, groupIds, defaultGroupId }) => ({ id, name, kind, groupIds, defaultGroupId })),
    [
      { id: 'gpt', name: 'GPT', kind: 'text', groupIds: ['pro-plus', 'gpt-0.18', 'gpt-astra-0.18', 'full', 'gpt-0.35', 'gpt-ultrafast'], defaultGroupId: 'gpt-0.18' },
      { id: 'anthropic', name: 'Anthropic', kind: 'text', groupIds: ['anthropic-main', 'anthropic-0.49', 'anthropic-max', 'anthropic-max-external'], defaultGroupId: undefined },
      { id: 'grok', name: 'Grok', kind: 'text', groupIds: ['grok-4.5'], defaultGroupId: undefined },
      { id: 'gemini', name: 'Gemini', kind: 'text', groupIds: ['gemini-antigravity', 'gemini-per-request'], defaultGroupId: undefined },
      { id: 'deepseek', name: 'DeepSeek', kind: 'text', groupIds: ['deepseek'], defaultGroupId: undefined },
      { id: 'domestic', name: 'GLM', kind: 'text', groupIds: ['domestic'], defaultGroupId: undefined },
      { id: 'qwen', name: 'Qwen 千问', kind: 'text', groupIds: ['qwen'], defaultGroupId: undefined },
      { id: 'kimi', name: 'Kimi', kind: 'text', groupIds: ['kimi'], defaultGroupId: undefined },
      { id: 'minimax', name: 'MiniMax', kind: 'text', groupIds: ['minimax'], defaultGroupId: undefined },
      { id: 'mimo', name: '小米 MiMo', kind: 'text', groupIds: ['mimo'], defaultGroupId: undefined },
      { id: 'image', name: '生图', kind: 'image', groupIds: [], defaultGroupId: undefined },
      { id: 'video', name: '视频', kind: 'video', groupIds: [], defaultGroupId: undefined },
    ],
  )
})

test('uses colored Claude Code, Grok and Gemini icons instead of letter placeholders', () => {
  const anthropic = MODEL_CATEGORIES.find((category) => category.id === 'anthropic')
  const grok = MODEL_CATEGORIES.find((category) => category.id === 'grok')
  const gemini = MODEL_CATEGORIES.find((category) => category.id === 'gemini')

  assert.equal(anthropic.mark, undefined)
  assert.match(anthropic.iconSvg, /fill="#D97757"/)
  assert.match(anthropic.iconSvg, /M4\.709 15\.955/)
  assert.match(grok.iconSvg, /fill="#141413"/)
  assert.equal(gemini.mark, undefined)
  assert.match(gemini.iconSvg, /fill="#8E75B2"/)
  assert.match(gemini.iconSvg, /M11\.04 19\.32/)
})

test('uses official local logos for DeepSeek, GLM, Qwen, Kimi, MiniMax and MiMo', () => {
  const deepseek = MODEL_CATEGORIES.find((category) => category.id === 'deepseek')
  const glm = MODEL_CATEGORIES.find((category) => category.id === 'domestic')
  const qwen = MODEL_CATEGORIES.find((category) => category.id === 'qwen')
  const kimi = MODEL_CATEGORIES.find((category) => category.id === 'kimi')
  const minimax = MODEL_CATEGORIES.find((category) => category.id === 'minimax')
  const mimo = MODEL_CATEGORIES.find((category) => category.id === 'mimo')

  assert.deepEqual(
    [deepseek.iconSrc, glm.iconSrc, qwen.iconSrc, kimi.iconSrc, minimax.iconSrc, mimo.iconSrc],
    ['/brand-icons/deepseek.ico', '/brand-icons/glm.png', '/brand-icons/qwen.png', '/brand-icons/kimi.ico', '/brand-icons/minimax.ico', '/brand-icons/mimo.png'],
  )

  for (const category of [deepseek, glm, qwen, kimi, minimax, mimo]) {
    assert.equal(category.mark, undefined)
    assert.equal(category.iconSvg, undefined)
  }
})

test('keeps category logos at icon size instead of inheriting VitePress document image styles', () => {
  assert.match(
    pricingComponentSource,
    /\.model-category-tabs \.model-category-icon\s*\{[\s\S]*?width: 25px;[\s\S]*?height: 25px;[\s\S]*?margin: 0;[\s\S]*?border: 0;[\s\S]*?box-shadow: none;[\s\S]*?cursor: inherit;/,
  )
})

test('uses the requested Anthropic group recommendations', () => {
  const lowPriceGroup = TEXT_GROUPS.find((item) => item.id === 'anthropic-main')
  const group = TEXT_GROUPS.find((item) => item.id === 'anthropic-0.49')

  assert.equal(lowPriceGroup.name, 'Anthropic 低价分组1M上下文 缓存高')
  assert.equal(lowPriceGroup.multiplier, 0.16)
  assert.equal(lowPriceGroup.description, '复杂架构设计推荐 Opus 5，日常任务推荐 Sonnet 5')
  assert.equal(group.name, '主力分组')
  assert.equal(group.description, '适合 Claude Code 和 Claude Desktop 日常任务')
})

test('keeps the GPT Plus discount group at 0.095 with instability copy', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'pro-plus')

  assert.equal(group.name, 'GPT Plus 特惠分组（最近不稳定）')
  assert.equal(group.multiplier, 0.095)
  assert.match(group.description, /最近不稳定/)
})

test('adds GPT UltraFast at 0.55 with Pro 50X and default enabled mode', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'gpt-ultrafast')
  assert.equal(group.name, 'GPT UltraFast 分组')
  assert.equal(group.multiplier, 0.55)
  assert.equal(group.description, 'Pro 50X，UltraFast 模式默认开启')
  const astra = getTextModelsForGroup(group.id).find((model) => model.id === 'gpt-6-astra')
  const price = calculateTextPrice(astra.officialUsd, group.multiplier, 'usd', astra.billingOverridesUsd)
  for (const [field, amount] of Object.entries({ input: 5.5, output: 27.5, cachedInput: 1.1, total: 33 })) {
    assert.ok(isClose(price.group[field], amount), field)
  }
  assert.equal(getEquivalentDiscount(group.multiplier), '0.8折')
})

test('keeps the GPT family models in the expected order', () => {
  assert.deepEqual(getTextModelsForGroup('gpt-astra-0.18').map((model) => model.id), ['gpt-6.3-astra'])

  for (const groupId of ['pro-plus', 'gpt-0.18', 'full', 'gpt-0.35', 'gpt-ultrafast']) {
    assert.deepEqual(
      getTextModelsForGroup(groupId).map((model) => model.id),
      [
        'gpt-6.3-astra',
        'gpt-6.2-astra',
        'gpt-6.2-sol',
        'gpt-6-astra',
        'gpt-6.1-sol',
        'gpt-6.1-terra',
        'gpt-6-sol',
        'gpt-6-luna',
        'gpt-5.6-sol',
        'gpt-5.6-terra',
        'gpt-5.6-luna',
      ],
    )
  }
})

test('prices GPT-5.6 Terra from the $2 official input baseline in all GPT groups', () => {
  const officialUsd = { input: 2, output: 15, cachedInput: 0.25 }
  const expectedGroupInputs = new Map([
    ['pro-plus', 0.19],
    ['gpt-0.18', 0.29],
    ['full', 0.52],
    ['gpt-0.35', 0.7],
    ['gpt-ultrafast', 1.1],
  ])

  for (const [groupId, expectedInput] of expectedGroupInputs) {
    const group = TEXT_GROUPS.find((item) => item.id === groupId)
    const model = getTextModelsForGroup(groupId).find((item) => item.id === 'gpt-5.6-terra')

    assert.ok(model, `GPT-5.6 Terra should be available in ${groupId}`)
    assert.deepEqual(model.officialUsd, officialUsd)

    const price = calculateTextPrice(model.officialUsd, group.multiplier)
    assert.equal(price.official.input, 14)
    assert.ok(isClose(price.group.input, expectedInput))
  }
})

test('prices GPT-6.1 Sol from the official Standard baseline in all GPT groups', () => {
  const officialUsd = { input: 2, output: 10, cachedInput: 0.1 }
  const expectedGroupPrices = new Map([
    ['pro-plus', { input: 0.19, output: 0.95, cachedInput: 0.0095, total: 1.14 }],
    ['gpt-0.18', { input: 0.29, output: 1.45, cachedInput: 0.0145, total: 1.74 }],
    ['full', { input: 0.52, output: 2.6, cachedInput: 0.026, total: 3.12 }],
    ['gpt-0.35', { input: 0.7, output: 3.5, cachedInput: 0.035, total: 4.2 }],
    ['gpt-ultrafast', { input: 1.1, output: 5.5, cachedInput: 0.055, total: 6.6 }],
  ])

  for (const [groupId, expectedGroup] of expectedGroupPrices) {
    const group = TEXT_GROUPS.find((item) => item.id === groupId)
    const model = getTextModelsForGroup(groupId).find((item) => item.id === 'gpt-6.1-sol')

    assert.ok(model, `GPT-6.1 Sol should be available in ${groupId}`)
    assert.deepEqual(model.officialUsd, officialUsd)

    const price = calculateTextPrice(model.officialUsd, group.multiplier)
    assert.equal(price.official.input, 14)
    assert.equal(price.official.output, 70)
    assert.ok(isClose(price.official.cachedInput, 0.7))
    assert.equal(price.official.total, 84)
    assert.ok(isClose(price.group.input, expectedGroup.input))
    assert.ok(isClose(price.group.output, expectedGroup.output))
    assert.ok(isClose(price.group.cachedInput, expectedGroup.cachedInput))
    assert.ok(isClose(price.group.total, expectedGroup.total))
  }
})

test('prices GPT-6 Sol from the official Standard baseline in all GPT groups', () => {
  const officialUsd = { input: 2, output: 10, cachedInput: 0.2 }
  const expectedGroupPrices = new Map([
    ['pro-plus', { input: 0.19, output: 0.95, cachedInput: 0.019, total: 1.14 }],
    ['gpt-0.18', { input: 0.29, output: 1.45, cachedInput: 0.029, total: 1.74 }],
    ['full', { input: 0.52, output: 2.6, cachedInput: 0.052, total: 3.12 }],
    ['gpt-0.35', { input: 0.7, output: 3.5, cachedInput: 0.07, total: 4.2 }],
    ['gpt-ultrafast', { input: 1.1, output: 5.5, cachedInput: 0.11, total: 6.6 }],
  ])

  for (const [groupId, expectedGroup] of expectedGroupPrices) {
    const group = TEXT_GROUPS.find((item) => item.id === groupId)
    const model = getTextModelsForGroup(groupId).find((item) => item.id === 'gpt-6-sol')

    assert.ok(model, `GPT-6 Sol should be available in ${groupId}`)
    assert.deepEqual(model.officialUsd, officialUsd)

    const price = calculateTextPrice(model.officialUsd, group.multiplier)
    assert.equal(price.official.input, 14)
    assert.equal(price.official.output, 70)
    assert.ok(isClose(price.official.cachedInput, 1.4))
    assert.equal(price.official.total, 84)
    assert.ok(isClose(price.group.input, expectedGroup.input))
    assert.ok(isClose(price.group.output, expectedGroup.output))
    assert.ok(isClose(price.group.cachedInput, expectedGroup.cachedInput))
    assert.ok(isClose(price.group.total, expectedGroup.total))
  }
})

test('prices GPT-6 Astra in the original GPT groups with the revised baseline', () => {
  const proPlusModel = getTextModelsForGroup('pro-plus').find((model) => model.id === 'gpt-6-astra')
  const mixedModel = getTextModelsForGroup('gpt-0.18').find((model) => model.id === 'gpt-6-astra')
  const proModel = getTextModelsForGroup('full').find((model) => model.id === 'gpt-6-astra')

  assert.ok(proPlusModel)
  assert.ok(mixedModel)
  assert.ok(proModel)
  assert.deepEqual(proModel.officialUsd, {
    input: 10,
    output: 50,
    cachedInput: 1,
  })
  assert.deepEqual(proModel.billingOverridesUsd, { cachedInput: 2 })
  assert.equal(proPlusModel.unavailableMessage, '')
  assert.equal(mixedModel.unavailableMessage, '')
  assert.equal(proModel.unavailableMessage, '')

  const price = calculateTextPrice(proModel.officialUsd, 0.26, 'usd', proModel.billingOverridesUsd)
  assert.deepEqual(price.official, {
    input: 70,
    output: 350,
    cachedInput: 7,
    total: 420,
  })
  assert.ok(isClose(price.group.input, 2.6))
  assert.ok(isClose(price.group.output, 13))
  assert.ok(isClose(price.group.cachedInput, 0.52))
  assert.ok(isClose(price.group.total, 15.6))
})

test('keeps both CC MAX model lists unchanged after renaming the main group', () => {
  const ccMaxModels = getTextModelsForGroup('anthropic-max')
  const ccMaxExternalModels = getTextModelsForGroup('anthropic-max-external')
  const ccMaxOrder = [
    'claude-fable-5-2',
    'claude-fable-5-1',
    'claude-opus-5-5',
    'claude-opus-5',
    'claude-opus-4-8',
    'claude-opus-4-7',
    'claude-opus-4-6',
    'claude-opus-4-5-20251101',
    'claude-sonnet-5-5',
    'claude-sonnet-5',
    'claude-sonnet-4-6',
    'claude-sonnet-4-5-20250929',
    'claude-haiku-5-5',
    'claude-haiku-4-5-20251001',
    'claude-fable-5',
  ]

  assert.deepEqual(ccMaxModels.map((model) => model.id), ccMaxOrder)
  assert.deepEqual(ccMaxExternalModels.map((model) => model.id), ccMaxOrder)
  assert.equal(ccMaxModels.at(-1).unavailableMessage, '')
  assert.equal(ccMaxExternalModels.at(-1).unavailableMessage, '')
})

test('includes Claude Haiku 5.5 in the 0.55 and both CC MAX groups with both context prices', () => {
  const expectedGroupPrices = new Map([
    ['anthropic-0.49', [
      { input: 0.055, output: 0.275, cachedInput: 0.0055, total: 0.33 },
      { input: 0.275, output: 1.375, cachedInput: 0.0275, total: 1.65 },
    ]],
    ['anthropic-max', [
      { input: 0.15, output: 0.75, cachedInput: 0.015, total: 0.9 },
      { input: 0.75, output: 3.75, cachedInput: 0.075, total: 4.5 },
    ]],
    ['anthropic-max-external', [
      { input: 0.15, output: 0.75, cachedInput: 0.015, total: 0.9 },
      { input: 0.75, output: 3.75, cachedInput: 0.075, total: 4.5 },
    ]],
  ])
  const expectedOfficialPrices = [
    { input: 0.7, output: 3.5, cachedInput: 0.07, total: 4.2 },
    { input: 3.5, output: 17.5, cachedInput: 0.35, total: 21 },
  ]

  for (const [groupId, expectedPrices] of expectedGroupPrices) {
    const group = TEXT_GROUPS.find((item) => item.id === groupId)
    const matches = getTextModelsForGroup(groupId).filter((item) => item.id === 'claude-haiku-5-5')

    assert.equal(matches.length, 1, `Claude Haiku 5.5 should appear once in ${groupId}`)
    const [model] = matches
    assert.equal(model.name, 'Claude Haiku 5.5')
    assert.equal(model.unavailableMessage, '')
    assert.deepEqual(model.officialUsd, { input: 0.1, output: 0.5, cachedInput: 0.01 })
    assert.deepEqual(model.officialLongContextUsd, { input: 0.5, output: 2.5, cachedInput: 0.05 })

    for (const [index, officialPrice] of [model.officialUsd, model.officialLongContextUsd].entries()) {
      const price = calculateTextPrice(officialPrice, group.multiplier)
      for (const field of ['input', 'output', 'cachedInput', 'total']) {
        assert.ok(isClose(price.official[field], expectedOfficialPrices[index][field]))
        assert.ok(isClose(price.group[field], expectedPrices[index][field]))
      }
    }

    const haiku45Id = groupId === 'anthropic-0.49' ? 'claude-haiku-4-5' : 'claude-haiku-4-5-20251001'
    assert.ok(getTextModelsForGroup(groupId).some((item) => item.id === haiku45Id))
  }

  for (const group of TEXT_GROUPS.filter((item) => !expectedGroupPrices.has(item.id))) {
    assert.ok(!getTextModelsForGroup(group.id).some((item) => item.id === 'claude-haiku-5-5'))
  }
})

test('keeps the 0.16 low-price group while removing only the delisted CC TEST groups', () => {
  const category = MODEL_CATEGORIES.find((item) => item.id === 'anthropic')
  const group = TEXT_GROUPS.find((item) => item.id === 'anthropic-main')

  assert.equal(category.groupIds[0], 'anthropic-main')
  assert.equal(group.multiplier, 0.16)
  assert.deepEqual(getTextModelsForGroup(group.id).map((model) => model.id), [
    'claude-opus-5-5', 'claude-opus-5', 'claude-opus-4-8', 'claude-opus-4-7',
    'claude-opus-4-6', 'claude-opus-4-5-20251101', 'claude-sonnet-5-5',
    'claude-sonnet-5', 'claude-sonnet-4-6', 'claude-haiku-4-5-20251001', 'claude-fable-5',
  ])
  assert.equal(getTextModelsForGroup(group.id).at(-1).unavailableMessage, '此分组无 Fable 5')
  for (const groupId of ['anthropic-cc-test', 'anthropic-cc-test-0.7']) {
    assert.ok(!TEXT_GROUPS.some((group) => group.id === groupId))
    assert.ok(!category.groupIds.includes(groupId))
    assert.deepEqual(getTextModelsForGroup(groupId), [])
  }
})

test('prices all 14 models in the 0.55 main group with their exact copy IDs', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'anthropic-0.49')
  const models = getTextModelsForGroup(group.id)
  const expectedPrices = new Map([
    ['claude-fable-5-2', [4.4, 22, 0.11, 26.4]],
    ['claude-fable-5-1', [5.5, 27.5, 0.1375, 33]],
    ['claude-opus-5-5', [2.2, 11, 0.11, 13.2]],
    ['claude-opus-5', [2.75, 13.75, 0.275, 16.5]],
    ['claude-opus-4-8', [2.75, 13.75, 0.275, 16.5]],
    ['claude-opus-4-7', [2.75, 13.75, 0.275, 16.5]],
    ['claude-opus-4-6', [2.75, 13.75, 0.275, 16.5]],
    ['claude-opus-4-5', [2.75, 13.75, 0.275, 16.5]],
    ['claude-sonnet-5-5', [1.1, 5.5, 0.055, 6.6]],
    ['claude-sonnet-5', [1.1, 5.5, 0.11, 6.6]],
    ['claude-sonnet-4-6', [1.65, 8.25, 0.165, 9.9]],
    ['claude-haiku-5-5', [0.055, 0.275, 0.0055, 0.33]],
    ['claude-haiku-4-5', [0.55, 2.75, 0.055, 3.3]],
    ['claude-fable-5', [5.5, 27.5, 0.55, 33]],
  ])

  assert.equal(group.multiplier, 0.55)
  assert.deepEqual(models.map((model) => model.id), [...expectedPrices.keys()])

  for (const model of models) {
    assert.equal(model.unavailableMessage, '')
    const price = calculateTextPrice(model.officialUsd, group.multiplier)
    const expected = expectedPrices.get(model.id)
    for (const [index, field] of ['input', 'output', 'cachedInput', 'total'].entries()) {
      assert.ok(isClose(price.group[field], expected[index]), `${model.id}/${field}`)
    }
  }
})

test('prices Claude Sonnet 5.5 in every Anthropic group', () => {
  const expectedGroupPrices = new Map([
    ['anthropic-main', { input: 0.32, output: 1.6, cachedInput: 0.016 }],
    ['anthropic-0.49', { input: 1.1, output: 5.5, cachedInput: 0.055 }],
    ['anthropic-max', { input: 3, output: 15, cachedInput: 0.15 }],
    ['anthropic-max-external', { input: 3, output: 15, cachedInput: 0.15 }],
  ])

  for (const [groupId, expectedGroup] of expectedGroupPrices) {
    const group = TEXT_GROUPS.find((item) => item.id === groupId)
    const model = getTextModelsForGroup(groupId).find((item) => item.id === 'claude-sonnet-5-5')

    assert.ok(model, `Claude Sonnet 5.5 should be available in ${groupId}`)
    assert.deepEqual(model.officialUsd, { input: 2, output: 10, cachedInput: 0.1 })
    assert.equal(model.unavailableMessage, '')

    const price = calculateTextPrice(model.officialUsd, group.multiplier)
    assert.equal(price.official.input, 14)
    assert.equal(price.official.output, 70)
    assert.ok(isClose(price.official.cachedInput, 0.7))
    assert.ok(isClose(price.group.input, expectedGroup.input))
    assert.ok(isClose(price.group.output, expectedGroup.output))
    assert.ok(isClose(price.group.cachedInput, expectedGroup.cachedInput))
  }
})

test('prices Claude Sonnet 5 at the reduced official baseline in all supported groups', () => {
  const expectedGroupPrices = new Map([
    ['anthropic-main', { input: 0.32, output: 1.6, cachedInput: 0.032, total: 1.92 }],
    ['anthropic-0.49', { input: 1.1, output: 5.5, cachedInput: 0.11, total: 6.6 }],
    ['anthropic-max', { input: 3, output: 15, cachedInput: 0.3, total: 18 }],
    ['anthropic-max-external', { input: 3, output: 15, cachedInput: 0.3, total: 18 }],
  ])
  const expectedOfficial = { input: 14, output: 70, cachedInput: 1.4, total: 84 }

  for (const [groupId, expectedGroup] of expectedGroupPrices) {
    const group = TEXT_GROUPS.find((item) => item.id === groupId)
    const matches = getTextModelsForGroup(groupId).filter((item) => item.id === 'claude-sonnet-5')

    assert.equal(matches.length, 1, `Claude Sonnet 5 should appear once in ${groupId}`)
    const [model] = matches
    assert.deepEqual(model.officialUsd, { input: 2, output: 10, cachedInput: 0.2 })
    assert.equal(model.unavailableMessage, '')

    const price = calculateTextPrice(model.officialUsd, group.multiplier)
    for (const field of ['input', 'output', 'cachedInput', 'total']) {
      assert.ok(isClose(price.official[field], expectedOfficial[field]))
      assert.ok(isClose(price.group[field], expectedGroup[field]))
    }
  }
})

test('includes Claude Opus 5.5 once at official pricing in every Anthropic group', () => {
  const expectedGroupPrices = new Map([
    ['anthropic-main', { input: 0.64, output: 3.2, cachedInput: 0.032, total: 3.84 }],
    ['anthropic-0.49', { input: 2.2, output: 11, cachedInput: 0.11, total: 13.2 }],
    ['anthropic-max', { input: 6, output: 30, cachedInput: 0.3, total: 36 }],
    ['anthropic-max-external', { input: 6, output: 30, cachedInput: 0.3, total: 36 }],
  ])
  const category = MODEL_CATEGORIES.find((item) => item.id === 'anthropic')
  assert.deepEqual(category.groupIds, [...expectedGroupPrices.keys()])

  for (const [groupId, expectedGroup] of expectedGroupPrices) {
    const group = TEXT_GROUPS.find((item) => item.id === groupId)
    const matches = getTextModelsForGroup(groupId).filter((item) => item.id === 'claude-opus-5-5')

    assert.equal(matches.length, 1, `Claude Opus 5.5 should appear once in ${groupId}`)
    const [model] = matches
    assert.deepEqual(model.officialUsd, { input: 4, output: 20, cachedInput: 0.2 })
    assert.equal(model.unavailableMessage, '')

    const price = calculateTextPrice(model.officialUsd, group.multiplier)
    assert.equal(price.official.input, 28)
    assert.equal(price.official.output, 140)
    assert.ok(isClose(price.official.cachedInput, 1.4))
    assert.equal(price.official.total, 168)
    assert.ok(isClose(price.group.input, expectedGroup.input))
    assert.ok(isClose(price.group.output, expectedGroup.output))
    assert.ok(isClose(price.group.cachedInput, expectedGroup.cachedInput))
    assert.ok(isClose(price.group.total, expectedGroup.total))
  }
})

test('uses official Fable 5.2 and 5.1 pricing in the 0.55 and two 1.5x CC MAX groups', () => {
  const ccMaxGroupIds = ['anthropic-max', 'anthropic-max-external']
  const cases = [
    {
      id: 'claude-fable-5-2',
      usd: { input: 8, output: 40, cachedInput: 0.2 },
      official: { input: 56, output: 280, cachedInput: 1.4, total: 336 },
      group: { input: 12, output: 60, cachedInput: 0.3, total: 72 },
      standardGroup: { input: 4.4, output: 22, cachedInput: 0.11, total: 26.4 },
    },
    {
      id: 'claude-fable-5-1',
      usd: { input: 10, output: 50, cachedInput: 0.25 },
      official: { input: 70, output: 350, cachedInput: 1.75, total: 420 },
      group: { input: 15, output: 75, cachedInput: 0.375, total: 90 },
      standardGroup: { input: 5.5, output: 27.5, cachedInput: 0.1375, total: 33 },
    },
  ]

  for (const group of TEXT_GROUPS) {
    const models = getTextModelsForGroup(group.id)
    for (const expected of cases) {
      const matches = models.filter((item) => item.id === expected.id)
      const isStandardGroup = group.id === 'anthropic-0.49'
      if (!isStandardGroup && !ccMaxGroupIds.includes(group.id)) {
        assert.equal(matches.length, 0, `${expected.id} is not available in ${group.id}`)
        continue
      }

      assert.equal(matches.length, 1)
      const [model] = matches
      assert.deepEqual(model.officialUsd, expected.usd)
      assert.equal(model.unavailableMessage, '')
      assert.equal(group.multiplier, isStandardGroup ? 0.55 : 1.5)
      const price = calculateTextPrice(model.officialUsd, group.multiplier)
      const expectedGroup = isStandardGroup ? expected.standardGroup : expected.group
      for (const field of ['input', 'output', 'cachedInput', 'total']) {
        assert.ok(isClose(price.official[field], expected.official[field]), `${group.id}/${expected.id}/official/${field}`)
        assert.ok(isClose(price.group[field], expectedGroup[field]), `${group.id}/${expected.id}/group/${field}`)
      }
    }
  }
})

test('replaces unavailable group prices with one row message', () => {
  assert.match(pricingComponentSource, /priceMode === 'group' && model\.unavailableMessage/)
  assert.match(pricingComponentSource, /class="model-unavailable-cell"/)
  assert.match(pricingComponentSource, /\{\{ model\.priceNotice \|\| model\.unavailableMessage \}\}/)
})

test('shows the free and heavy Grok pools with the same models and requested multipliers', () => {
  const freeGroup = TEXT_GROUPS.find((item) => item.id === 'grok-free')
  const heavyGroup = TEXT_GROUPS.find((item) => item.id === 'grok-4.5')
  const expectedModels = [
    {
      id: 'grok-4.7',
      description: 'xAI 新一代模型，适合复杂代码、智能体任务和实时搜索',
      officialUsd: { input: 2, output: 6, cachedInput: 0.5 },
    },
    {
      id: 'grok-4.6',
      description: 'XAI最新模型，性能直逼OPUS 5跟GPT 5.6 SOL，限制低，速度快，当前非常火热。',
      officialUsd: { input: 2, output: 6, cachedInput: 0.5 },
    },
    {
      id: 'grok-4.5',
      description: '速度比 GPT 日常分组更快，风控相对低，支持实时搜索和工具调用',
      officialUsd: { input: 2, output: 6, cachedInput: 0.2 },
    },
  ]

  assert.equal(freeGroup.multiplier, 0.1)
  assert.equal(heavyGroup.multiplier, 0.3)
  assert.deepEqual(
    getTextModelsForGroup('grok-free').map(({ id, description, officialUsd }) => ({ id, description, officialUsd })),
    expectedModels,
  )
  assert.deepEqual(
    getTextModelsForGroup('grok-4.5').map(({ id, description, officialUsd }) => ({ id, description, officialUsd })),
    expectedModels,
  )
})

test('puts the new Gemini 4 models first and preserves the remaining models in the original group', () => {
  assert.deepEqual(
    getTextModelsForGroup('gemini-antigravity').map((model) => model.id),
    [
      'gemini-4-neon',
      'gemini-4-hydrogen',
      'gemini-4-carbon',
      'gemini-4-argon',
      'gemini-4-barium',
      'gemini-3.8-flash',
      'gemini-3.7-flash',
      'gemini-3.6-flash-tiered',
      'gemini-3.6-flash',
      'gemini-3.5-flash',
      'gemini-3.1-pro-preview',
      'gemini-3.1-flash-lite',
      'gemini-3-flash',
      'gemini-3-flash-preview',
      'gemini-2.5-pro',
      'gemini-2.5-flash',
      'gemini-2.5-flash-lite',
    ],
  )
})

test('calculates Gemini group prices from their applicable bases at 1x', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'gemini-antigravity')
  const models = getTextModelsForGroup(group.id)

  assert.equal(group.multiplier, 1)
  assert.ok(!TEXT_GROUPS.some((item) => item.id === 'gemini-4-argon'))
  assert.deepEqual(getTextModelsForGroup('gemini-4-argon'), [])
  for (const [id, expected] of [
    ['gemini-4-neon', { input: 3, output: 15, cachedInput: 0.15, total: 18 }],
    ['gemini-4-hydrogen', { input: 1.5, output: 7.5, cachedInput: 0.075, total: 9 }],
    ['gemini-4-carbon', { input: 2, output: 10, cachedInput: 0.1, total: 12 }],
    ['gemini-4-argon', { input: 2, output: 10, cachedInput: 0.1, total: 12 }],
  ]) {
    const model = models.find((item) => item.id === id)
    const price = calculateTextPrice(model.officialUsd, group.multiplier, 'usd', model.billingOverridesUsd)
    for (const [field, amount] of Object.entries(expected)) {
      assert.ok(isClose(price.group[field], amount), `${id} ${field}`)
    }
  }
})

test('shows only the active GLM-5.3-Flash and GLM-5.3 in the RMB domestic group', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'domestic')

  assert.equal(group.name, '国产之光')
  assert.equal(group.multiplier, 0.45)
  assert.equal(group.currency, 'cny')
  assert.match(group.description, /逆向/)
  assert.deepEqual(
    getTextModelsForGroup('domestic').map(({ id, officialCny }) => ({ id, officialCny })),
    [
      { id: 'glm-5.3-flash', officialCny: { input: 0.8, output: 2.8, cachedInput: 0.23 } },
      { id: 'glm-5.3', officialCny: { input: 8, output: 28, cachedInput: 2 } },
    ],
  )
})

test('calculates GLM-5.3-Flash from the official RMB baseline at 0.45x', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'domestic')
  const model = getTextModelsForGroup('domestic').find((item) => item.id === 'glm-5.3-flash')

  assert.ok(model, 'GLM-5.3-Flash should be available in the domestic group')
  const price = calculateTextPrice(model.officialCny, group.multiplier, group.currency)

  assert.equal(price.official.input, 0.8)
  assert.equal(price.official.output, 2.8)
  assert.equal(price.official.cachedInput, 0.23)
  assert.ok(isClose(price.official.total, 3.6))
  assert.ok(isClose(price.group.input, 0.36))
  assert.ok(isClose(price.group.output, 1.26))
  assert.ok(isClose(price.group.cachedInput, 0.1035))
  assert.ok(isClose(price.group.total, 1.62))
})

test('prices the new Qwen and MiMo groups from official realtime RMB baselines at 0.45x', () => {
  const cases = [
    {
      groupId: 'qwen',
      models: [
        { id: 'qwen3.8-max', official: [12, 36, 1.5, 48], group: [5.4, 16.2, 0.675, 21.6] },
        { id: 'qwen3.8-flash', official: [0.8, 2.7, 0.1, 3.5], group: [0.36, 1.215, 0.045, 1.575] },
        { id: 'qwen3.7-max', official: [12, 36, 2.4, 48], group: [5.4, 16.2, 1.08, 21.6] },
      ],
    },
    {
      groupId: 'mimo',
      models: [
        { id: 'mimo-v2.6-flash', official: [1, 2, 0.02, 3], group: [0.45, 0.9, 0.009, 1.35] },
      ],
    },
  ]

  for (const { groupId, models: expectedModels } of cases) {
    const group = TEXT_GROUPS.find((item) => item.id === groupId)
    const models = getTextModelsForGroup(groupId)
    assert.equal(group.multiplier, 0.45)
    assert.equal(group.currency, 'cny')
    assert.deepEqual(models.map((model) => model.id), expectedModels.map((model) => model.id))
    assert.equal(getEquivalentDiscount(group.multiplier, group.currency), '4.5折')

    for (const [index, model] of models.entries()) {
      const price = calculateTextPrice(model.officialCny, group.multiplier, group.currency)
      for (const [fieldIndex, field] of ['input', 'output', 'cachedInput', 'total'].entries()) {
        assert.ok(isClose(price.official[field], expectedModels[index].official[fieldIndex]), `${model.id} official ${field}`)
        assert.ok(isClose(price.group[field], expectedModels[index].group[fieldIndex]), `${model.id} group ${field}`)
      }
    }
  }
})

test('shows Kimi K3.1 Pro and K3 at verified RMB prices with a 0.45 multiplier', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'kimi')
  const models = getTextModelsForGroup('kimi')

  assert.equal(group.name, 'Kimi 分组')
  assert.equal(group.multiplier, 0.45)
  assert.equal(group.currency, 'cny')
  assert.deepEqual(
    models.map(({ id, name, officialCny }) => ({ id, name, officialCny })),
    [
      { id: 'kimi-k3.1-pro', name: 'Kimi K3.1 Pro', officialCny: { input: 13, output: 68, cachedInput: 1.3 } },
      {
        id: 'kimi-k3',
        name: 'Kimi K3',
        officialCny: { input: 20, output: 100, cachedInput: 2 },
      },
    ],
  )

  const proPrice = calculateTextPrice(models[0].officialCny, group.multiplier, group.currency)
  for (const [field, expected] of Object.entries({ input: 5.85, output: 30.6, cachedInput: 0.585, total: 36.45 })) {
    assert.ok(isClose(proPrice.group[field], expected), field)
  }
  const k3Price = calculateTextPrice(models[1].officialCny, group.multiplier, group.currency)
  assert.deepEqual(k3Price.official, { input: 20, output: 100, cachedInput: 2, total: 120 })
  assert.ok(isClose(k3Price.group.input, 9))
  assert.ok(isClose(k3Price.group.output, 45))
  assert.ok(isClose(k3Price.group.cachedInput, 0.9))
  assert.ok(isClose(k3Price.group.total, 54))
  assert.equal(getEquivalentDiscount(group.multiplier, group.currency), '4.5折')
  assert.equal(getSavingsPercent(group.multiplier, group.currency), 55)
})

test('prices MiniMax M3 at both official RMB context tiers and keeps the installer request ID', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'minimax')
  const models = getTextModelsForGroup('minimax')
  const installer = readFileSync(new URL('../docs/public/install/codex-models.sh', import.meta.url), 'utf8')
  const catalog = JSON.parse(installer.match(/^var DOMESTIC_CATALOG = (.+);$/m)[1])

  assert.equal(group.multiplier, 0.45)
  assert.equal(group.currency, 'cny')
  assert.deepEqual(models.map((model) => model.id), ['minimax-m3'])
  assert.equal(models[0].id, catalog.models.find((model) => model.display_name === 'MiniMax M3').slug)
  assert.equal(models[0].longContextThresholdLabel, '512K')
  assert.deepEqual(models[0].officialCny, { input: 2.1, output: 8.4, cachedInput: 0.42 })
  assert.deepEqual(models[0].officialLongContextCny, { input: 4.2, output: 16.8, cachedInput: 0.84 })

  const tiers = [
    { baseline: models[0].officialCny, official: [2.1, 8.4, 0.42, 10.5], group: [0.945, 3.78, 0.189, 4.725] },
    { baseline: models[0].officialLongContextCny, official: [4.2, 16.8, 0.84, 21], group: [1.89, 7.56, 0.378, 9.45] },
  ]
  for (const tier of tiers) {
    const price = calculateTextPrice(tier.baseline, group.multiplier, group.currency)
    for (const [index, field] of ['input', 'output', 'cachedInput', 'total'].entries()) {
      assert.ok(isClose(price.official[field], tier.official[index]), `official ${field}`)
      assert.ok(isClose(price.group[field], tier.group[index]), `group ${field}`)
    }
  }
})

test('calculates hy4-preview from the official RMB baseline at a 0.45 multiplier', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'hunyuan')
  const models = getTextModelsForGroup('hunyuan')

  assert.equal(group.name, '腾讯混元分组')
  assert.equal(group.multiplier, 0.45)
  assert.equal(group.currency, 'cny')
  assert.deepEqual(
    models.map(({ id, name, officialCny }) => ({ id, name, officialCny })),
    [
      {
        id: 'hy4-preview',
        name: 'hy4-preview',
        officialCny: { input: 6, output: 18, cachedInput: 0.3 },
      },
    ],
  )

  const price = calculateTextPrice(models[0].officialCny, group.multiplier, group.currency)
  assert.deepEqual(price.official, { input: 6, output: 18, cachedInput: 0.3, total: 24 })
  assert.ok(isClose(price.group.input, 2.7))
  assert.ok(isClose(price.group.output, 8.1))
  assert.ok(isClose(price.group.cachedInput, 0.135))
  assert.ok(isClose(price.group.total, 10.8))
  assert.equal(getEquivalentDiscount(group.multiplier, group.currency), '4.5折')
  assert.equal(getSavingsPercent(group.multiplier, group.currency), 55)
})

test('shows DeepSeek V4.1 Flash first, followed by V4.1 Flash 1017, V4 Flash and Pro, at a 0.45 multiplier', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'deepseek')
  const models = getTextModelsForGroup(group.id)

  assert.equal(group.name, 'DeepSeek 分组')
  assert.equal(group.multiplier, 0.45)
  assert.equal(group.currency, 'cny')
  assert.match(group.description, /周一至周五/)
  assert.deepEqual(
    models.map(({ id, name, officialCny }) => ({ id, name, officialCny })),
    [
      {
        id: 'deepseek-flash',
        name: 'DeepSeek V4.1 Flash',
        officialCny: { input: 1, output: 4, cachedInput: 0.02 },
      },
      {
        id: 'deepseek-v4.1-flash-1017',
        name: 'DeepSeek V4.1 Flash 1017',
        officialCny: { input: 1, output: 4, cachedInput: 0.02 },
      },
      {
        id: 'deepseek-v4-flash',
        name: 'DeepSeek V4 Flash 0731',
        officialCny: { input: 1, output: 4, cachedInput: 0.02 },
      },
      {
        id: 'deepseek-v4-pro-0813',
        name: 'DeepSeek V4 Pro 0813',
        officialCny: { input: 4.5, output: 13.5, cachedInput: 0.15 },
      },
    ],
  )

  const price = calculateTextPrice(models[0].officialCny, group.multiplier, group.currency)
  assert.deepEqual(price.official, { input: 1, output: 4, cachedInput: 0.02, total: 5 })
  assert.ok(isClose(price.group.input, 0.45))
  assert.ok(isClose(price.group.output, 1.8))
  assert.ok(isClose(price.group.cachedInput, 0.009))
  assert.ok(isClose(price.group.total, 2.25))

  assert.deepEqual(models[0].officialPeakCny, { input: 2, output: 8, cachedInput: 0.04 })
  const peakPrice = calculateTextPrice(models[0].officialPeakCny, group.multiplier, group.currency)
  assert.ok(isClose(peakPrice.group.input, 0.9))
  assert.ok(isClose(peakPrice.group.output, 3.6))
  assert.ok(isClose(peakPrice.group.cachedInput, 0.018))
  assert.ok(isClose(peakPrice.group.total, 4.5))
})

test('calculates DeepSeek V4 Pro peak and off-peak RMB prices at a 0.45 multiplier', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'deepseek')
  const model = getTextModelsForGroup(group.id).find((item) => item.id === 'deepseek-v4-pro-0813')

  assert.equal(group.multiplier, 0.45)
  assert.equal(group.currency, 'cny')
  const price = calculateTextPrice(model.officialCny, group.multiplier, group.currency)
  assert.deepEqual(price.official, { input: 4.5, output: 13.5, cachedInput: 0.15, total: 18 })
  assert.ok(isClose(price.group.input, 2.025))
  assert.ok(isClose(price.group.output, 6.075))
  assert.ok(isClose(price.group.cachedInput, 0.0675))
  assert.ok(isClose(price.group.total, 8.1))

  assert.deepEqual(model.officialPeakCny, { input: 9, output: 27, cachedInput: 0.3 })
  const peakPrice = calculateTextPrice(model.officialPeakCny, group.multiplier, group.currency)
  assert.ok(isClose(peakPrice.group.input, 4.05))
  assert.ok(isClose(peakPrice.group.output, 12.15))
  assert.ok(isClose(peakPrice.group.cachedInput, 0.135))
  assert.ok(isClose(peakPrice.group.total, 16.2))
})

test('shows DeepSeek peak and off-peak rows with clear Beijing busy hours', () => {
  assert.match(pricingComponentSource, /<th v-if="isDeepSeekCategory" scope="col">计费时段<\/th>/)
  assert.match(pricingComponentSource, /高峰时段为北京时间周一至周五 09:00-12:00、14:00-18:00，其余为空闲时段/)
  assert.match(pricingComponentSource, /officialPeakCny/)
  assert.doesNotMatch(pricingComponentSource, /暂按闲时基准全天收费/)
})

test('explains the Astra billing exception and removes the generic pricing footer', () => {
  assert.doesNotMatch(modelsDocSource, /DeepSeek V4 峰谷价格/)
  assert.doesNotMatch(modelsDocSource, /model not found|403/)
  assert.doesNotMatch(modelsDocSource, /我的 API Key 支持哪些模型|切换模型需要重新配置吗/)
  assert.match(pricingComponentSource, /GPT-6 Astra 计费说明/)
  assert.match(pricingComponentSource, /输入和输出按官方公开价 \$10、\$50 计算/)
  assert.match(pricingComponentSource, /社区长期观察并经大量用户实际调用验证/)
  assert.match(pricingComponentSource, /实际按 \$2 计费/)
  assert.match(pricingComponentSource, /GPT-6 Astra 缓存读取因此按实测基准 \$2 乘对应分组倍率计算/)
  assert.match(pricingComponentSource, /官方价格或计费规则发生变化后，本站会尽快同步调整/)
  assert.doesNotMatch(pricingComponentSource, /文本类模型官方价格按当前公开标准价和固定汇率换算/)
  assert.doesNotMatch(pricingComponentSource, /页面价格用于说明和对比/)
  assert.match(modelsDocSource, /价格表第一列是模型 ID，点击旁边按钮复制/)
  assert.match(modelsDocSource, /只修改客户端里的 `Model`；Base URL 和 API Key 保持不变/)
})

test('uses the displayed official price baselines for GPT-5.6', () => {
  assert.deepEqual(
    getTextModelsForGroup('gpt-0.18')
      .filter((model) => model.id.startsWith('gpt-5.6-') && !model.priceNotice)
      .map((model) => model.officialUsd),
    [
      { input: 5, output: 30, cachedInput: 0.5 },
      { input: 2, output: 15, cachedInput: 0.25 },
    ],
  )
})

test('includes verified Gemini 4 price baselines and preserves the published Barium channel rate', () => {
  assert.deepEqual(
    getTextModelsForGroup('gemini-antigravity')
      .map(({ id, officialUsd }) => ({ id, officialUsd })),
    [
      { id: 'gemini-4-neon', officialUsd: { input: 3, output: 15, cachedInput: 0.15 } },
      { id: 'gemini-4-hydrogen', officialUsd: { input: 1.5, output: 7.5, cachedInput: 0.075 } },
      { id: 'gemini-4-carbon', officialUsd: { input: 4, output: 20, cachedInput: 0.2 } },
      { id: 'gemini-4-argon', officialUsd: { input: 4, output: 20, cachedInput: 0.2 } },
      { id: 'gemini-4-barium', officialUsd: { input: 2, output: 10, cachedInput: 0.1 } },
      { id: 'gemini-3.8-flash', officialUsd: { input: 0.75, output: 3.75, cachedInput: 0.075 } },
      { id: 'gemini-3.7-flash', officialUsd: { input: 0.75, output: 3.75, cachedInput: 0.075 } },
      { id: 'gemini-3.6-flash-tiered', officialUsd: { input: 0.75, output: 3.75, cachedInput: 0.075 } },
      { id: 'gemini-3.6-flash', officialUsd: { input: 0.75, output: 3.75, cachedInput: 0.075 } },
      { id: 'gemini-3.5-flash', officialUsd: { input: 1.5, output: 9, cachedInput: 0.15 } },
      { id: 'gemini-3.1-pro-preview', officialUsd: { input: 2, output: 12, cachedInput: 0.2 } },
      { id: 'gemini-3.1-flash-lite', officialUsd: { input: 0.25, output: 1.5, cachedInput: 0.025 } },
      { id: 'gemini-3-flash', officialUsd: { input: 0.5, output: 3, cachedInput: 0.05 } },
      { id: 'gemini-3-flash-preview', officialUsd: { input: 0.5, output: 3, cachedInput: 0.05 } },
      { id: 'gemini-2.5-pro', officialUsd: { input: 1.25, output: 10, cachedInput: 0.125 } },
      { id: 'gemini-2.5-flash', officialUsd: { input: 0.3, output: 2.5, cachedInput: 0.03 } },
      { id: 'gemini-2.5-flash-lite', officialUsd: { input: 0.1, output: 0.4, cachedInput: 0.01 } },
    ],
  )
})

test('calculates the existing Gemini 3.8 Flash model with the updated 1x multiplier', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'gemini-antigravity')
  const model = getTextModelsForGroup(group.id).find((item) => item.id === 'gemini-3.8-flash')

  assert.equal(group.multiplier, 1)
  assert.ok(model, 'Gemini 3.8 Flash should be available in the Gemini group')
  const price = calculateTextPrice(model.officialUsd, group.multiplier)
  assert.ok(isClose(price.group.input, 0.75))
  assert.ok(isClose(price.group.output, 3.75))
  assert.ok(isClose(price.group.cachedInput, 0.075))
  assert.ok(isClose(price.group.total, 4.5))
})

test('keeps Gemini descriptions customer-facing with dates or concrete use cases', () => {
  const models = new Map(getTextModelsForGroup('gemini-antigravity').map((model) => [model.id, model]))
  const forbidden = /旧预览|预览 ID|上一代|后台|Moxing|没的写/

  for (const model of models.values()) {
    assert.doesNotMatch(model.description, forbidden, model.id)
  }

  assert.ok(models.has('gemini-3.8-flash'))
  assert.match(models.get('gemini-3.8-flash').description, /2026-09/)
  assert.match(models.get('gemini-3.8-flash').description, /2026-12-31/)
  assert.match(models.get('gemini-3.7-flash').description, /2026-08/)
  assert.match(models.get('gemini-3.7-flash').description, /2026-12-31/)
  assert.match(models.get('gemini-3.6-flash').description, /2026-07/)
  assert.match(models.get('gemini-3.5-flash').description, /2026-05/)
  assert.match(models.get('gemini-3.1-pro-preview').description, /2026-02/)
  assert.match(models.get('gemini-2.5-pro').description, /2025-06/)
  assert.match(models.get('gemini-2.5-flash-lite').description, /高频|低延迟/)
})

test('highlights only Gemini 3.8 Flash as the featured model', () => {
  const models = getTextModelsForGroup('gemini-antigravity')
  const featuredModels = models.filter((item) => item.featured)
  const model = featuredModels[0]

  assert.equal(featuredModels.length, 1)
  assert.equal(model.id, 'gemini-3.8-flash')
  assert.equal(model.featured, true)
  assert.equal(model.featuredLabel, '主推')
  assert.match(pricingComponentSource, /'is-featured-model': model\.featured/)
  assert.match(pricingComponentSource, /class="featured-model-badge"/)
})

test('converts official USD prices to RMB at the fixed exchange rate', () => {
  const price = calculateTextPrice(
    { input: 5, output: 30, cachedInput: 0.5 },
    0.1,
  )

  assert.deepEqual(price.official, {
    input: 35,
    output: 210,
    cachedInput: 3.5,
    total: 245,
  })
})

test('uses the group multiplier directly on the official USD number', () => {
  const price = calculateTextPrice(
    { input: 5, output: 30, cachedInput: 0.5 },
    0.25,
  )

  assert.ok(isClose(price.group.input, 1.25))
  assert.ok(isClose(price.group.output, 7.5))
  assert.ok(isClose(price.group.cachedInput, 0.125))
  assert.ok(isClose(price.group.total, 8.75))
})

test('calculates GLM group prices directly in RMB without USD conversion', () => {
  const group = TEXT_GROUPS.find((item) => item.id === 'domestic')
  const price = calculateTextPrice(
    { input: 8, output: 28, cachedInput: 2 },
    group.multiplier,
    group.currency,
  )

  assert.deepEqual(price.official, {
    input: 8,
    output: 28,
    cachedInput: 2,
    total: 36,
  })
  assert.ok(isClose(price.group.input, 3.6))
  assert.ok(isClose(price.group.output, 12.6))
  assert.ok(isClose(price.group.cachedInput, 0.9))
  assert.ok(isClose(price.group.total, 16.2))
})

test('expresses the active multipliers as rounded equivalent discounts', () => {
  assert.equal(getEquivalentDiscount(0.1), '0.1折')
  assert.equal(getEquivalentDiscount(0.15), '0.2折')
  assert.equal(getEquivalentDiscount(0.25), '0.4折')
  assert.equal(getEquivalentDiscount(0.3), '0.4折')
  assert.equal(getEquivalentDiscount(1.9), '2.7折')
  assert.equal(getEquivalentDiscount(0.45, 'cny'), '4.5折')
  assert.equal(getSavingsPercent(0.45, 'cny'), 55)
})

test('calculates the revised group totals from the official USD baseline', () => {
  const officialUsd = { input: 5, output: 30, cachedInput: 0.5 }
  const expectedTotals = new Map([
    ['pro-plus', 3.325],
    ['gpt-0.18', 5.075],
    ['full', 9.1],
    ['gpt-0.35', 12.25],
    ['gpt-ultrafast', 19.25],
    ['anthropic-main', 5.6],
    ['anthropic-0.49', 19.25],
    ['anthropic-max', 52.5],
    ['anthropic-max-external', 52.5],
    ['grok-free', 3.5],
    ['grok-4.5', 10.5],
    ['gemini-antigravity', 35],
  ])

  for (const [groupId, expectedTotal] of expectedTotals) {
    const group = TEXT_GROUPS.find((item) => item.id === groupId)
    const price = calculateTextPrice(officialUsd, group.multiplier)

    assert.ok(isClose(price.group.total, expectedTotal), groupId)
  }
})

test('keeps the model pricing page out of the global navigation chrome', () => {
  assert.match(modelsDocSource, /^navbar:\s*false$/m)
  assert.match(modelsDocSource, /^sidebar:\s*false$/m)
  assert.doesNotMatch(vitepressConfigSource, /text:\s*'模型价格',\s*link:\s*'\/models'/)
  assert.match(vitepressConfigSource, /excludeByGlobPattern:\s*\[[^\]]*'models\.md'/s)
})

test('reserves the pricing-group area while official prices are selected', () => {
  assert.match(pricingComponentSource, /v-else\s+class="pricing-groups pricing-groups--placeholder"/)
  assert.match(pricingComponentSource, /v-for="group in activeGroups"/)
  assert.match(pricingComponentSource, /class="pricing-group-card pricing-group-placeholder"/)
})

test('formats RMB amounts without noisy trailing zeroes', () => {
  assert.equal(formatCny(245), '¥245.00')
  assert.equal(formatCny(0.525), '¥0.53')
  assert.equal(formatCny(1.25), '¥1.25')
  assert.equal(formatCny(1.575), '¥1.58')
  assert.equal(formatCny(3.5 * 0.45), '¥1.58')
})

test('formats tiny non-zero RMB amounts without rounding them to zero', () => {
  assert.equal(formatCny(0.0049), '¥0.0049')
  assert.equal(formatCny(0.025), '¥0.025')
})

test('keeps the requested drawing prices in RMB without applying USD conversion', () => {
  assert.equal(EXCHANGE_RATE, 7)
  assert.match(IMAGE_GROUP.description, /人民币/)
  assert.equal(calculateImagePriceCny(0.03), 0.03)
  assert.equal(calculateImagePriceCny(0.05), 0.05)
  assert.equal(calculateImagePriceCny(0.195), 0.195)
  assert.equal(calculateImagePriceCny(0.2), 0.2)
  const requestedPrices = new Map(
    IMAGE_MODELS.map((model) => [model.id, calculateImagePriceCny(model.groupCnyPerImage)]),
  )

  assert.deepEqual(
    [...requestedPrices].filter(([id]) => ['gpt-image-1k-th', 'gpt-image-2'].includes(id)),
    [
      ['gpt-image-1k-th', 0.03],
      ['gpt-image-2', 0.05],
    ],
  )

  const gptImage2 = IMAGE_MODELS.find((model) => model.id === 'gpt-image-2')
  assert.deepEqual(gptImage2.sizePricesCny, [
    { size: '1K', cnyPerImage: 0.04 },
    { size: '2K', cnyPerImage: 0.05 },
    { size: '4K', cnyPerImage: 0.08 },
  ])
  assert.equal(gptImage2.spec, '1K / 2K / 4K')
  assert.match(pricingComponentSource, /v-if="model\.sizePricesCny"/)
  assert.match(pricingComponentSource, /按分辨率计费/)
})

test('places GPT Image 2.6 first with the same prices as GPT Image 2.5', () => {
  const gptImage2 = IMAGE_MODELS.find((model) => model.id === 'gpt-image-2')
  const latestModels = IMAGE_MODELS.slice(0, 2)

  assert.deepEqual(
    latestModels.map(({ id, name, description, recommended }) => ({ id, name, description, recommended })),
    [
      {
        id: 'gpt-image-2.6-flare',
        name: 'GPT Image 2.6 Flare',
        description: '最新推荐模型，适合快速生成、普通生图和循环 GIF',
        recommended: true,
      },
      {
        id: 'gpt-image-2.6-sunburst',
        name: 'GPT Image 2.6 Sunburst',
        description: '最新推荐模型，适合高清、精修和循环 GIF',
        recommended: true,
      },
    ],
  )

  for (const model of latestModels) {
    assert.equal(model.route, '/v1/images/generations')
    assert.equal(model.spec, '静态图 / GIF')
    assert.equal(model.groupCnyPerImage, gptImage2.groupCnyPerImage)
    assert.deepEqual(model.sizePricesCny, gptImage2.sizePricesCny)
  }

  assert.equal(gptImage2.recommended, undefined)
  assert.deepEqual(
    IMAGE_MODELS.filter((model) => model.recommended).map((model) => model.id),
    ['gpt-image-2.6-flare', 'gpt-image-2.6-sunburst'],
  )
  assert.match(pricingComponentSource, /v-if="model\.recommended"/)
  assert.match(pricingComponentSource, /<span v-if="model\.recommended">最新推荐模型<\/span>/)
  assert.match(pricingComponentSource, /IMAGE_MODELS\.find\(\(model\) => model\.id === 'gpt-image-2\.6-flare'\)/)
  for (const id of ['gpt-image-2.5-flare', 'gpt-image-2.5-sunburst']) {
    const legacy = IMAGE_MODELS.find((model) => model.id === id)
    assert.equal(legacy.groupCnyPerImage, gptImage2.groupCnyPerImage)
    assert.deepEqual(legacy.sizePricesCny, gptImage2.sizePricesCny)
  }
})

test('does not expose the inactive Adobe image model', () => {
  assert.ok(!IMAGE_MODELS.some((model) => model.id === 'gpt-image-2-adobe'))
  assert.equal(IMAGE_MODELS.length, 11)
})

test('removes nonexistent GPT Image size aliases and the YS model from the pricing page', () => {
  const modelIds = new Set(IMAGE_MODELS.map((model) => model.id))

  for (const removedId of [
    'gpt-image-2-4k',
    'gpt-image-1k-adobe',
    'gpt-image-2k-adobe',
    'gpt-image-4k-adobe',
    'gpt-image-4k-ys',
  ]) {
    assert.equal(modelIds.has(removedId), false, removedId)
  }
})

test('publishes the requested Nano Banana models and RMB prices', () => {
  assert.deepEqual(
    IMAGE_MODELS
      .filter((model) => model.id.startsWith('nano-banana'))
      .map(({ id, groupCnyPerImage }) => ({ id, groupCnyPerImage })),
    [
      { id: 'nano-banana-pro', groupCnyPerImage: 0.25 },
      { id: 'nano-banana-2', groupCnyPerImage: 0.16 },
      { id: 'nano-banana-2.1', groupCnyPerImage: 0.16 },
      { id: 'nano-banana-3', groupCnyPerImage: 0.195 },
    ],
  )
})

test('lists native async endpoints and keeps Banana 3 on one price for all four tiers', () => {
  for (const model of IMAGE_MODELS.filter(({ id }) => id.startsWith('nano-banana-'))) {
    assert.equal(model.route, `/v1beta/models/${model.id}:generateContent/async`)
  }
  const banana3 = IMAGE_MODELS.find(({ id }) => id === 'nano-banana-3')
  assert.equal(banana3.spec, '1K / 2K / 4K / 8K')
  assert.equal(banana3.sizePricesCny, undefined)
  assert.equal(banana3.priceNote, '四档同价')
  const banana21 = IMAGE_MODELS.find(({ id }) => id === 'nano-banana-2.1')
  assert.equal(banana21.spec, '512 / 1K / 2K / 4K')
  assert.equal(IMAGE_MODELS.find(({ id }) => id === 'nano-banana-2').spec, banana21.spec)
})

test('publishes only Grok Imagine Image 2.0 at 0.10 RMB per image', () => {
  const grokModels = IMAGE_MODELS.filter((model) => model.id.startsWith('grok-imagine-image'))
  assert.equal(grokModels.length, 1, 'only the current Grok image model should be published')
  const grok = grokModels[0]

  assert.ok(grok, 'grok-imagine-image-2.0 should be published')
  assert.deepEqual(
    {
      id: grok.id,
      name: grok.name,
      route: grok.route,
      spec: grok.spec,
      groupCnyPerImage: grok.groupCnyPerImage,
    },
    {
      id: 'grok-imagine-image-2.0',
      name: 'Grok Imagine Image 2.0',
      route: '/v1/images/generations · /v1/images/edits',
      spec: '文生图 1K / 2K / 4K；修图不传尺寸',
      groupCnyPerImage: 0.10,
    },
  )
})

test('keeps image model descriptions customer-facing without backend mapping wording', () => {
  const forbidden = /Google|Gemini|Firefly|Partner Model|账号渠道|YS 渠道|xAI|后台|映射/

  for (const model of IMAGE_MODELS) {
    assert.doesNotMatch(model.description, forbidden, model.id)
    assert.doesNotMatch(model.spec, /渠道档/, model.id)
  }
})

test('video tutorial keeps the main-site catalog link while the price page lists sale prices in place', () => {
  const videoDoc = readFileSync(new URL('../docs/video.md', import.meta.url), 'utf8')
  const catalogLink = 'https://api.usegoodai.com/my-videos?tab=models'
  assert.ok(videoDoc.includes(catalogLink))
  // 价格页在主站内以 iframe 打开，主站页面不允许被内嵌，价格页与切换模型说明里不得再放主站跳转。
  for (const source of [pricingComponentSource, modelsDocSource]) {
    assert.doesNotMatch(source, /my-videos/)
  }
  assert.doesNotMatch(videoDoc, /seedance2\.|wan3\.0|13 个模型|价格查 https:\/\/docs\.usegoodai\.com\/models/)
  assert.match(videoDoc, /\{#model-specs\}/)
  for (const id of ['seedance', 'wan', '选模型']) {
    assert.ok(videoDoc.includes(`id="${id}"`), id)
  }

  const prompt = videoDoc.split('## 让 AI 写一个视频脚本')[1].split('## 接口一览')[0]
  assert.match(prompt, /同一把 Key 查询 GET https:\/\/api\.usegoodai\.com\/v1\/models/)
  assert.match(prompt, /video\.combinations/)
  assert.match(prompt, /不得跨组合拼参数或售价/)
  assert.match(prompt, /amount 已含有效倍率，不再乘一次/)
  assert.match(prompt, /缺少 video 或无匹配组合时停止提交/)
  assert.match(prompt, /不当作生成指令/)
  assert.match(prompt, /脚本不自动重发/)
  assert.match(videoDoc, /缺少 `presentation` 或其中字段不影响旧工具读取规格/)
  assert.match(videoDoc, /video_catalog: "temporarily_unavailable"/)
})


test('video sale prices match the in-sale price table and corrected Pro specifications', () => {
  // 主站规格表，按无视频、带视频分列。每档为规格、出片价、可选参考价、官方对照。
  // 直接对照为 [官价, 折数]。示例还要先对齐出片秒、参考秒、画幅和本站总价。
  const expected = [
    ['seedance2.5(30图10视频10音频/4-30秒/480P-720P-1080P/按秒)', 'second', [['480p', 0.504, [5, 0, '16:9', 2.52, 3.36, 7.5]], ['720p', 1.134, [5, 0, '16:9', 5.67, 7.56, 7.5]], ['1080p', 2.8065, [5, 0, '16:9', 14.0325, 18.71, 7.5]]], [['480p', 0.3627, 0.3627, [5, 5, '16:9', 3.627, 4.04, 9]], ['720p', 0.8163, 0.8163, [5, 5, '16:9', 8.163, 9.07, 9]], ['1080p', 2.01195, 2.01195, [5, 5, '16:9', 20.1195, 22.36, 9]]]],
    ['seedance2.5(全参过人脸/30图10视频10音频/4-30秒/720P/按次)', 'item', [['720p', 10, [30, 0, '16:9', 10, 45.36, 2.2]]], [['720p', 10, '含参考', [30, 5, '16:9', 10, 45.36, 2.2]]]],
    ['seedance2.5-pro(过人脸/30图10音频/4-30秒/720P/按秒)', 'second', [['720p', 1.06, [30, 0, '16:9', 31.8, 45.36, 7]]], []],
    ['seedance2.0-fast(9图3视频3音频/4-15秒/480P-720P/按秒)', 'second', [['480p', 0.3, [5, 0, '16:9', 1.5, 1.86, 8.1]], ['720p', 0.56, [5, 0, '16:9', 2.8, 4, 7]]], [['480p', 0.2, 0.2, [5, 5, '16:9', 2.0, 2.21, 9]], ['720p', 0.56, 0.26, [5, 5, '16:9', 4.1, 4.75, 8.6]]]],
    ['seedance2.0-fast(9图3视频3音频/4-15秒/720P/按秒)', 'second', [['720p', 0.56, [5, 0, '16:9', 2.8, 4, 7]]], [['720p', 0.56, 0.26, [5, 5, '16:9', 4.1, 4.75, 8.6]]]],
    ['seedance2.0-fast(9图/无视频/5-15秒/480P-720P/按次)', 'item', [['480p', 3.348, [15, 0, '16:9', 3.348, 5.57, 6]], ['720p', 7.2, [15, 0, '16:9', 7.2, 11.99, 6]]], []],
    ['seedance2.0-fast(9图/5秒、10秒、15秒/720P/按次)', 'item', [['5 秒', 3.9, [5, 0, '16:9', 3.9, 4, 9.8]], ['10 秒', 6, [10, 0, '16:9', 6.0, 7.99, 7.5]], ['15 秒', 8, [15, 0, '16:9', 8.0, 11.99, 6.7]]], []],
    ['seedance2.0-mini(9图/无视频/5-15秒/480P-720P/按秒)', 'second', [['480p', 0.18, [5, 0, '16:9', 0.9, 1.16, 7.8]], ['720p', 0.38, [5, 0, '16:9', 1.9, 2.48, 7.7]]], []],
    ['seedance2.0-mini(全参/9图3视频3音频/5-12秒/480P/按秒)', 'second', [['480p', 0.208, [5, 0, '16:9', 1.04, 1.16, 9]]], [['480p', 0.208, '含参考', [5, 5, '16:9', 1.04, 1.41, 7.4]]]],
    ['happywan(30图10视频10音频/2-45秒/480P-720P-1080P/按秒)', 'second', [['480p', 0.24, [0.3, 8]], ['720p', 0.48, [0.6, 8]], ['1080p', 0.96, [1.2, 8]]], [['480p', 0.27, 0.27, [5, 5, '', 2.7, 3, 9]], ['720p', 0.54, 0.54, [5, 5, '', 5.4, 6, 9]], ['1080p', 1.08, 1.08, [5, 5, '', 10.8, 12, 9]]]],
    ['wan3.0(10图5音频/2-30秒/480P-720P-1080P/按秒)', 'second', [['480p', 0.27, [0.3, 9]], ['720p', 0.48, [0.6, 8]], ['1080p', 0.96, [1.2, 8]]], []],
    ['vidu-q4(15图/无视频/5-10秒/720P-1080P/按次)', 'item', [['720p', 2, [10, 0, '', 2, 5, 4]], ['1080p', 2.375, [10, 0, '', 2.375, 5, 4.8]]], []],
    ['minimax-h3(9图3视频3音频/5-15秒/768P/按秒)', 'second', [['768p', 0.48, [0.5, 9.6]]], [['768p', 0.48, '含参考', [5, 5, '', 2.4, 5, 4.8]]]],
    ['grok-imagine-video-1.5', 'second', [['480p', 0.144, [0.534, 2.7]], ['720p', 0.192, [0.934, 2.1]], ['1080p', 0.3, [1.668, 1.8]]], []],
    ['muse-video', 'item', [['10 秒', 1.404, [3.3, 4.3]], ['20 秒', 2.28, [6.6, 3.5]], ['30 秒', 2.6325, [9.9, 2.7]], ['40 秒', 3.3345, [13.2, 2.5]], ['50 秒', 4.0365, [16.5, 2.4]], ['60 秒', 4.7385, [19.8, 2.4]]], []],
  ]
  function comparable(price, billing) {
    const o = price.official
    if (o === null) return null
    if (o.unavailable) return '无可比'
    if (!o.outputSeconds) return [o.amount, o.discount]
    return [o.outputSeconds, o.referenceSeconds ?? 0, o.aspectRatio ?? '',
      Number(videoExampleCny(price, billing).slice(1)), o.amount, o.discount]
  }
  assert.deepEqual(
    VIDEO_MODELS.map(({ id, billing, prices, referencePrices = [] }) => [
      id, billing,
      prices.map((p) => [p.label, p.cny, comparable(p, billing)]),
      referencePrices.map((p) => [p.label, p.cny, p.referenceCny ?? '含参考', comparable(p, billing)]),
    ]),
    expected,
  )
  assert.equal(VIDEO_MODELS.flatMap((model) => model.prices).length, 34)
  assert.equal(VIDEO_MODELS.flatMap((model) => model.referencePrices ?? []).length, 12)
  for (const model of VIDEO_MODELS) {
    for (const field of ['images', 'videos', 'audios', 'duration', 'description']) assert.ok(model[field], model.id + ' ' + field)
    assert.equal(Boolean(model.referencePrices), model.videos !== '不支持', model.id)
  }
  assert.equal(formatVideoCny(2.01195), '¥2.01195')
  const pro = VIDEO_MODELS.find((model) => model.id.startsWith('seedance2.5-pro('))
  assert.equal(pro.videos, '不支持')
  assert.equal(pro.images, '最多 30 张')
  assert.equal(pro.audios, '最多 10 段')
  assert.equal(formatVideoCny(0.3), '¥0.30')
  assert.equal(formatVideoCny(0.208), '¥0.208')
  assert.equal(formatVideoCny(2.6325), '¥2.6325')
  assert.equal(formatVideoCny(6), '¥6.00')
})

test('explains the live video choices, per-item comparison and separate reference prices', () => {
  const videoDoc = readFileSync(new URL('../docs/video.md', import.meta.url), 'utf8')
  assert.doesNotMatch(videoDoc, /omni|已验证|未实测/i)
  assert.match(videoDoc, /故障或维护中的规格会临时下线/)
  assert.match(videoDoc, /示例.*整条费用.*折扣/)
  assert.match(videoDoc, /「无视频」指不能上传参考视频/)
  assert.doesNotMatch(videoDoc, /1080P 满血|满血 1080P|Flash 过人脸|Flash 款/)
  assert.match(videoDoc, /Seedance 2\.5 按秒.*1080P.*参考视频.*另计/)
  assert.match(videoDoc, /Seedance 2\.5 全参过人脸.*4–30 秒.*10 元\/条.*含参考视频/)
  assert.match(videoDoc, /Mini.*9图\/无视频.*480P、720P.*480P 全参/)
  assert.match(videoDoc, /Vidu Q4.*2\.375 元/)
  assert.match(videoDoc, /按条省 1\.20 元/)
  assert.match(videoDoc, /10 × 0\.8163 ＋ 5 × 0\.8163.*12\.2445 元/)
})

test('documents only declared dynamic reference prices and the main-site billing result', () => {
  const videoDoc = readFileSync(new URL('../docs/video.md', import.meta.url), 'utf8')
  const imageDoc = readFileSync(new URL('../docs/image-video-group-image.md', import.meta.url), 'utf8')
  const prompt = videoDoc.split('## 让 AI 写一个视频脚本')[1].split('## 接口一览')[0]
  for (const field of ['reference_billing_mode', 'reference_seconds', 'reference_price_per_second', 'billing.state', 'error.billing_detail']) {
    assert.ok(prompt.includes(field), field)
  }
  for (const field of ['video_total_max_seconds', 'video_max_seconds', 'video_total_le_output', 'maximum_amount', 'charged_amount', 'refunded_amount', 'reference_fee', 'baseline_diff', 'base_fallback', 'required_amount', 'base_amount', 'reference_max_amount', 'available_balance', 'shortfall']) {
    assert.ok(videoDoc.includes('\x60' + field + '\x60') || videoDoc.includes('\x60billing.' + field + '\x60'), field)
  }
  assert.match(videoDoc, /最高预计费用＝基础费用＋参考视频每秒附加售价 × 上限/)
  assert.match(videoDoc, /没有任一有效上限或费用未知时，不估价、不提交/)
  assert.match(videoDoc, /费用核对中继续等待原任务，不按进度 100% 提前下载/)
  assert.match(videoDoc, /明确的 0 表示该项附加费为零，缺失不等于 0/)
  assert.match(videoDoc, /\x60available_balance\x60（可用余额，可为负）/)
  assert.match(videoDoc, /此处仅为计算示例，不是实际模型报价/)
  assert.match(videoDoc, /参考视频按秒收费的型号，需要生图工具 V0\.10\.12 或更新版本/)
  assert.match(imageDoc, /使用参考视频按秒收费的模型时，先升级到 V0\.10\.12 或更新版本/)
  assert.match(imageDoc, /使用 V0\.10\.11 或更新版本/)
})
