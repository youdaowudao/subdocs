import test from 'node:test'
import assert from 'node:assert/strict'
import { createServer } from 'vite'
import vue from '@vitejs/plugin-vue'
import { createSSRApp } from 'vue'
import { renderToString } from 'vue/server-renderer'

test('renders the 0.35 GPT VIP group with all model prices and the Astra cache override', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const expected = [
      ['gpt-6.3-astra', ['¥2.80', '¥14.00', '¥0.14', '¥16.80']],
      ['gpt-6.2-astra', ['¥2.80', '¥14.00', '¥0.14', '¥16.80']],
      ['gpt-6.2-sol', ['¥0.70', '¥3.50', '¥0.035', '¥4.20']],
      ['gpt-6-astra', ['¥3.50', '¥17.50', '¥0.70', '¥21.00']],
      ['gpt-6.1-sol', ['¥0.70', '¥3.50', '¥0.035', '¥4.20']],
      ['gpt-6.1-terra', ['¥0.35', '¥1.75', '¥0.0175', '¥2.10']],
      ['gpt-6-sol', ['¥0.70', '¥3.50', '¥0.07', '¥4.20']],
      ['gpt-6-luna', null],
      ['gpt-5.6-sol', ['¥1.75', '¥10.50', '¥0.18', '¥12.25']],
      ['gpt-5.6-terra', ['¥0.70', '¥5.25', '¥0.0875', '¥5.95']],
      ['gpt-5.6-luna', null],
    ]
    const officialPrices = new Map([
      ['gpt-6.3-astra', ['¥56.00', '¥280.00', '¥2.80', '¥336.00']],
      ['gpt-6.2-astra', ['¥56.00', '¥280.00', '¥2.80', '¥336.00']],
      ['gpt-6.2-sol', ['¥14.00', '¥70.00', '¥0.70', '¥84.00']],
      ['gpt-6-astra', ['¥70.00', '¥350.00', '¥7.00', '¥420.00']],
    ])

    for (const priceMode of ['group', 'official']) {
      const component = {
        ...pricing,
        setup(props, context) {
          const state = pricing.setup(props, context)
          state.activeGroupId.value = 'gpt-0.35'
          state.priceMode.value = priceMode
          return state
        },
      }
      const html = await renderToString(createSSRApp(component))
      const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
        .map(([row]) => row)
        .filter((row) => row.includes('class="model-id-cell"'))

      assert.equal(rows.length, expected.length)
      assert.doesNotMatch(html, /NaN|价格待确认|本站三个 GPT 分组/)
      for (const [index, [id, amounts]] of expected.entries()) {
        assert.ok(rows[index].includes(`<strong>${id}</strong>`))
        assert.ok(rows[index].includes(`aria-label="复制 ${id}"`))
        if (amounts === null) {
          assert.match(rows[index], /本站不提供 Luna，后台对接的是 gpt-6\.2-sol/)
          assert.doesNotMatch(rows[index], /¥|\$|group-price|official-price|saving-badge/)
          continue
        }
        if (priceMode === 'group') {
          const actual = [...rows[index].matchAll(/<strong class="group-price">([^<]+)</g)]
            .map((match) => match[1])
          assert.deepEqual(actual, amounts, id)
        }
      }
      const legacyAstraIndex = expected.findIndex(([id]) => id === 'gpt-6-astra')
      if (priceMode === 'group') {
        const activeCard = html.match(/<button\b[^>]*class="[^"]*pricing-group-card[^"]*"[^>]*aria-pressed="true"[^>]*>[\s\S]*?<\/button>/)[0]
        assert.match(activeCard, /GPT VIP 分组/)
        assert.match(activeCard, /0\.35 倍率/)
        assert.match(rows[legacyAstraIndex], /实测基准 \$2 × 0\.35/)
      } else {
        for (const [id, amounts] of officialPrices) {
          const row = rows.find((item) => item.includes('<strong>' + id + '</strong>'))
          const actual = [...row.matchAll(/<strong class="official-price">([^<]+)</g)]
            .map((match) => match[1])
          assert.deepEqual(actual, amounts, id)
        }
      }
    }
  } finally {
    await server.close()
  }
})

test('renders GPT-6.3 Astra standard prices and the applicable model rows in each GPT group', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    for (const [groupId, groupPrices] of [
      ['pro-plus', ['¥0.76', '¥3.80', '¥0.038', '¥4.56']],
      ['gpt-0.18', ['¥1.16', '¥5.80', '¥0.058', '¥6.96']],
      ['gpt-astra-0.18', ['¥1.60', '¥8.00', '¥0.08', '¥9.60']],
      ['full', ['¥2.08', '¥10.40', '¥0.10', '¥12.48']],
      ['gpt-0.35', ['¥2.80', '¥14.00', '¥0.14', '¥16.80']],
      ['gpt-ultrafast', ['¥4.40', '¥22.00', '¥0.22', '¥26.40']],
    ]) {
      for (const priceMode of ['group', 'official']) {
        const component = {
          ...pricing,
          setup(props, context) {
            const state = pricing.setup(props, context)
            state.activeGroupId.value = groupId
            state.priceMode.value = priceMode
            return state
          },
        }
        const html = await renderToString(createSSRApp(component))
        const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)].map(([row]) => row)
        const astra = rows.find((row) => row.includes('<strong>gpt-6.3-astra</strong>'))
        assert.ok(astra, groupId)
        assert.match(astra, /aria-label="复制 gpt-6\.3-astra"/)
        assert.match(astra, /27\.2 万/)
        assert.doesNotMatch(astra, /实测基准/)
        const prices = [...astra.matchAll(/<strong class="(?:group|official)-price">([^<]+)</g)].map((match) => match[1])
        assert.deepEqual(prices, priceMode === 'group' ? groupPrices : ['¥56.00', '¥280.00', '¥2.80', '¥336.00'], groupId)
        if (groupId === 'gpt-astra-0.18') {
          assert.match(html, /GPT 6\.3 Astra 分组0\.2/)
          assert.deepEqual(rows.filter((row) => row.includes('aria-label="复制 ')), [astra])
          assert.doesNotMatch(html, /GPT-6 Astra 缓存读取按实测|class="astra-pricing-note"/)
          continue
        }
        assert.match(html, /GPT-6 Astra 缓存读取按实测/)
        assert.match(html, /class="astra-pricing-note"/)
        for (const id of ['gpt-6-luna', 'gpt-5.6-luna']) {
          const row = rows.find((item) => item.includes(`<strong>${id}</strong>`))
          assert.ok(row, `${groupId}/${priceMode}/${id}`)
          assert.match(row, /本站不提供 Luna，后台对接的是 gpt-6\.2-sol/)
          assert.doesNotMatch(row, /¥|\$|group-price|official-price|saving-badge/)
        }
      }
    }
  } finally {
    await server.close()
  }
})

test('renders the GPT UltraFast group, Pro 50X default mode and 0.55 prices', async () => {
  const server = await createServer({ configFile: false, plugins: [vue()], server: { middlewareMode: true }, appType: 'custom' })
  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const component = {
      ...pricing,
      setup(props, context) {
        const state = pricing.setup(props, context)
        state.activeGroupId.value = 'gpt-ultrafast'
        return state
      },
    }
    const html = await renderToString(createSSRApp(component))
    const cards = [...html.matchAll(/<button\b[^>]*class="[^"]*pricing-group-card[^"]*"[^>]*>[\s\S]*?<\/button>/g)].map(([card]) => card)
    assert.equal(cards.length, 6)
    const active = cards.find((card) => card.includes('aria-pressed="true"'))
    assert.match(active, /GPT UltraFast 分组/)
    assert.match(active, /0\.55 倍率/)
    assert.match(html, /Pro 50X，UltraFast 模式默认开启/)
    const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)].map(([row]) => row)
    for (const [id, expected] of [
      ['gpt-6.2-astra', ['¥4.40', '¥22.00', '¥0.22', '¥26.40']],
      ['gpt-6.2-sol', ['¥1.10', '¥5.50', '¥0.055', '¥6.60']],
      ['gpt-6-astra', ['¥5.50', '¥27.50', '¥1.10', '¥33.00']],
    ]) {
      const row = rows.find((item) => item.includes(`<strong>${id}</strong>`))
      assert.ok(row, id)
      assert.deepEqual([...row.matchAll(/<strong class="group-price">([^<]+)</g)].map((match) => match[1]), expected, id)
    }
  } finally {
    await server.close()
  }
})

test('renders all current Gemini token and per-request prices', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')

    const expected = [
      ['gemini-4-neon', ['¥3.00', '¥15.00', '¥0.15', '¥18.00'], ['¥21.00', '¥105.00', '¥1.05', '¥126.00']],
      ['gemini-4-hydrogen', ['¥1.50', '¥7.50', '¥0.075', '¥9.00'], ['¥10.50', '¥52.50', '¥0.53', '¥63.00']],
      ['gemini-4-carbon', ['¥4.00', '¥20.00', '¥0.20', '¥24.00'], ['¥28.00', '¥140.00', '¥1.40', '¥168.00']],
      ['gemini-3.8-flash', ['¥0.75', '¥3.75', '¥0.075', '¥4.50'], ['¥5.25', '¥26.25', '¥0.53', '¥31.50']],
      ['gemini-3.1-flash-lite-preview', ['¥1.50', '¥7.50', '¥0.075', '¥9.00'], ['¥10.50', '¥52.50', '¥0.53', '¥63.00']],
    ]

    for (const priceMode of ['group', 'official']) {
      const component = {
        ...pricing,
        setup(props, context) {
          const state = pricing.setup(props, context)
          state.setCategory('gemini')
          state.priceMode.value = priceMode
          return state
        },
      }
      const html = await renderToString(createSSRApp(component))
      const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
        .map(([row]) => row)
        .filter((row) => row.includes('class="model-id-cell"'))
      const ids = rows.map((row) => row.match(/<strong>(gemini-[^<]+)<\/strong>/)[1])

      assert.deepEqual(ids, expected.map(([id]) => id))
      assert.doesNotMatch(html, /价格待确认|NaN|Argon 专用分组|0\.8 倍率/)
      assert.doesNotMatch(rows[0], /待启用/)
      assert.match(rows[3], /2026-12-31/)
      assert.match(rows[4], /gemini-4-hydrogen/)

      const priceClass = priceMode === 'group' ? 'group-price' : 'official-price'
      for (const row of rows) {
        assert.equal([...row.matchAll(new RegExp(`<strong class="${priceClass}">([^<]+)<`, 'g'))].length, 4)
        for (const label of ['输入价格', '输出价格', '缓存读取', '输入 + 输出合计']) {
          assert.ok(row.includes(`data-label="${label}"`))
        }
      }
      for (const [index, [id, groupAmounts, officialAmounts]] of expected.entries()) {
        assert.ok(rows[index].includes(`aria-label="复制 ${id}"`))
        const amounts = [...rows[index].matchAll(new RegExp(`<strong class="${priceClass}">([^<]+)<`, 'g'))]
          .map((match) => match[1])
        assert.deepEqual(amounts, priceMode === 'group' ? groupAmounts : officialAmounts, id)
        assert.doesNotMatch(rows[index], /分组报价基准|渠道基准/)
      }
      if (priceMode === 'group') {
        const cards = [...html.matchAll(/<button\b[^>]*class="[^"]*pricing-group-card[^"]*"[^>]*>[\s\S]*?<\/button>/g)]
        assert.equal(cards.length, 2)
        assert.match(cards[0][0], /aria-pressed="true"/)
        assert.match(cards[0][0], /<strong>Gemini 分组（缓存85%）<\/strong>/)
        assert.match(cards[0][0], /1 倍率/)
        assert.match(cards[1][0], /gemini按次/)
        assert.match(cards[1][0], /aria-pressed="false"/)
      }
    }

    const perRequestComponent = {
      ...pricing,
      setup(props, context) {
        const state = pricing.setup(props, context)
        state.setCategory('gemini')
        state.activeGroupId.value = 'gemini-per-request'
        return state
      },
    }
    const html = await renderToString(createSSRApp(perRequestComponent))
    const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
      .map(([row]) => row)
      .filter((row) => row.includes('class="model-id-cell"'))
    const expectedPerRequest = [
      ['gemini-4-neon', '$0.11'],
      ['gemini-4-hydrogen', '$0.03'],
      ['gemini-helium', '$0.03'],
      ['gemini-3.8-flash', '$0.03'],
      ['gemini-3.6-flash', '$0.02'],
      ['gemini-3.5-flash-lite', '$0.02'],
      ['gemini-3.1-pro-preview', '$0.09'],
      ['gemini-3.1-flash-lite', '$0.02'],
      ['gemini-3-flash-preview', '$0.02'],
      ['gemini-4-carbon', '$0.255', true],
      ['gemini-4-argon', '$0.225', true],
    ]
    assert.equal(rows.length, expectedPerRequest.length)
    assert.doesNotMatch(html, /NaN|\$0\.12|price-mode-switch/)
    assert.match(html, /<th scope="col">每次请求价格<\/th>/)
    const cards = [...html.matchAll(/<button\b[^>]*class="[^"]*pricing-group-card[^"]*"[^>]*>[\s\S]*?<\/button>/g)]
    assert.equal(cards.length, 2)
    assert.match(cards[1][0], /aria-pressed="true"/)
    for (const [index, [id, amount, unopened = false]] of expectedPerRequest.entries()) {
      assert.match(rows[index], new RegExp(`<strong>${id}</strong>`))
      assert.ok(rows[index].includes(`aria-label="复制 ${id}"`))
      assert.ok(rows[index].includes(`<strong class="group-price">${amount}</strong>`))
      assert.match(rows[index], /\/ 次/)
      assert.equal(rows[index].includes('<span>未开放</span>'), unopened, id)
    }

  } finally {
    await server.close()
  }
})

test('renders verified Qwen and MiMo IDs with RMB prices in their 0.45 groups', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const cases = [
      {
        groupId: 'qwen',
        models: [
          { id: 'qwen3.8-max', official: ['¥12.00', '¥36.00', '¥1.50', '¥48.00'], group: ['¥5.40', '¥16.20', '¥0.68', '¥21.60'] },
          { id: 'qwen3.8-flash', official: ['¥0.80', '¥2.70', '¥0.10', '¥3.50'], group: ['¥0.36', '¥1.22', '¥0.045', '¥1.58'] },
          { id: 'qwen3.7-max', official: ['¥12.00', '¥36.00', '¥2.40', '¥48.00'], group: ['¥5.40', '¥16.20', '¥1.08', '¥21.60'] },
        ],
      },
      {
        groupId: 'kimi',
        models: [
          { id: 'kimi-k3.1-pro', official: ['¥13.00', '¥68.00', '¥1.30', '¥81.00'], group: ['¥5.85', '¥30.60', '¥0.59', '¥36.45'] },
          { id: 'kimi-k3', official: ['¥20.00', '¥100.00', '¥2.00', '¥120.00'], group: ['¥9.00', '¥45.00', '¥0.90', '¥54.00'] },
        ],
      },
      {
        groupId: 'mimo',
        models: [
          { id: 'mimo-v2.6-flash', official: ['¥1.00', '¥2.00', '¥0.02', '¥3.00'], group: ['¥0.45', '¥0.90', '¥0.009', '¥1.35'] },
        ],
      },
    ]

    for (const { groupId, models } of cases) {
      for (const priceMode of ['group', 'official']) {
        const component = {
          ...pricing,
          setup(props, context) {
            const state = pricing.setup(props, context)
            state.activeCategory.value = groupId
            state.activeGroupId.value = groupId
            state.priceMode.value = priceMode
            return state
          },
        }
        const html = await renderToString(createSSRApp(component))
        const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
          .map(([row]) => row)
          .filter((row) => row.includes('class="model-id-cell"'))

        assert.equal(rows.length, models.length)
        for (const [index, model] of models.entries()) {
          const row = rows[index]
          assert.ok(row.includes(`<strong>${model.id}</strong>`))
          assert.ok(row.includes(`aria-label="复制 ${model.id}"`))
          const priceClass = priceMode === 'group' ? 'group-price' : 'official-price'
          const amounts = [...row.matchAll(new RegExp(`<strong class="${priceClass}">([^<]+)<`, 'g'))]
            .map((match) => match[1])
          assert.deepEqual(amounts, model[priceMode], `${groupId}/${priceMode}/${model.id}`)
          if (priceMode === 'group') assert.match(row, /省 55%/)
        }
        assert.doesNotMatch(html, /NaN|价格待确认|official-usd/)
        if (priceMode === 'group') {
          assert.match(html, /0\.45 倍率/)
          assert.match(html, /4\.5折/)
        }
      }
    }
  } finally {
    await server.close()
  }
})

test('opens Anthropic on the existing 0.16 low-price group while keeping the 0.55 main group available', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const component = {
      ...pricing,
      setup(props, context) {
        const state = pricing.setup(props, context)
        state.setCategory('anthropic')
        assert.equal(state.activeGroupId.value, 'anthropic-main')
        return state
      },
    }
    const html = await renderToString(createSSRApp(component))
    const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
      .map(([row]) => row)
      .filter((row) => row.includes('class="model-id-cell"'))
    assert.equal(rows.length, 11)
    const opusRow = rows.find((row) => row.includes('<strong>claude-opus-5-5</strong>'))
    const prices = [...opusRow.matchAll(/<strong class="group-price">([^<]+)</g)].map((match) => match[1])
    assert.deepEqual(prices, ['¥0.64', '¥3.20', '¥0.032', '¥3.84'])
    assert.match(html, /0\.16 倍率/)
    assert.match(html, /主力分组/)
    assert.match(html, /0\.55 倍率/)
    assert.match(rows.at(-1), /此分组无 Fable 5/)
    assert.doesNotMatch(rows.at(-1), /class="group-price"/)
    assert.doesNotMatch(html, /CCTEST|xcctest/)
  } finally {
    await server.close()
  }
})

test('renders the 14 models and exact copy IDs in the 0.55 main group', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const expectedIds = [
      'claude-fable-5-2', 'claude-fable-5-1',
      'claude-opus-5-5', 'claude-opus-5', 'claude-opus-4-8', 'claude-opus-4-7',
      'claude-opus-4-6', 'claude-opus-4-5', 'claude-sonnet-5-5', 'claude-sonnet-5',
      'claude-sonnet-4-6', 'claude-haiku-5-5', 'claude-haiku-4-5', 'claude-fable-5',
    ]
    const expectedPrices = {
      group: {
        'claude-fable-5-2': ['¥4.40', '¥22.00', '¥0.11', '¥26.40'],
        'claude-opus-5-5': ['¥2.20', '¥11.00', '¥0.11', '¥13.20'],
        'claude-sonnet-5-5': ['¥1.10', '¥5.50', '¥0.055', '¥6.60'],
        'claude-fable-5': ['¥5.50', '¥27.50', '¥0.55', '¥33.00'],
      },
      official: {
        'claude-fable-5-2': ['¥56.00', '¥280.00', '¥1.40', '¥336.00'],
        'claude-opus-5-5': ['¥28.00', '¥140.00', '¥1.40', '¥168.00'],
        'claude-sonnet-5-5': ['¥14.00', '¥70.00', '¥0.70', '¥84.00'],
        'claude-fable-5': ['¥70.00', '¥350.00', '¥7.00', '¥420.00'],
      },
    }

    for (const priceMode of ['group', 'official']) {
      const component = {
        ...pricing,
        setup(props, context) {
          const state = pricing.setup(props, context)
          state.activeCategory.value = 'anthropic'
          state.activeGroupId.value = 'anthropic-0.49'
          state.priceMode.value = priceMode
          return state
        },
      }
      const html = await renderToString(createSSRApp(component))
      const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
        .map(([row]) => row)
        .filter((row) => row.includes('class="model-id-cell"'))
      const ids = rows.map((row) => row.match(/<strong>(claude-[^<]+)<\/strong>/)[1])

      assert.deepEqual(ids, expectedIds, `${priceMode} should show all 14 supported models`)
      for (const [index, row] of rows.entries()) {
        assert.ok(row.includes(`aria-label="复制 ${expectedIds[index]}"`))
        const priceClass = priceMode === 'group' ? 'group-price' : 'official-price'
        const priceCount = expectedIds[index] === 'claude-haiku-5-5' ? 8 : 4
        assert.equal([...row.matchAll(new RegExp(`class="${priceClass}"`, 'g'))].length, priceCount)
        const expectedAmounts = expectedPrices[priceMode][expectedIds[index]]
        if (expectedAmounts) {
          const amounts = [...row.matchAll(new RegExp(`<strong class="${priceClass}">([^<]+)<`, 'g'))]
            .map((match) => match[1])
          assert.deepEqual(amounts, expectedAmounts, `${priceMode}/${expectedIds[index]}`)
        }
      }
      assert.doesNotMatch(html, /NaN|价格待确认|此分组无|claude-sonnet-4-5|CCTEST|xcctest/)
      if (priceMode === 'group') {
        assert.match(html, /主力分组/)
        assert.match(html, /0\.55 倍率/)
        assert.doesNotMatch(html, /Claude 0\.49 分组|0\.49 倍率/)
        assert.match(html, /低价分组1M上下文 缓存高/)
        assert.match(html, /0\.16 倍率/)
        assert.equal([...html.matchAll(/<button\b[^>]*class="[^"]*\bpricing-group-card\b[^"]*"[^>]*>/g)].length, 4)
      }
    }
  } finally {
    await server.close()
  }
})

test('renders Fable 5.2 first in both CC MAX groups with the correct prices and copy ID', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const expectedPrices = {
      group: ['¥12.00', '¥60.00', '¥0.30', '¥72.00'],
      official: ['¥56.00', '¥280.00', '¥1.40', '¥336.00'],
    }
    for (const groupId of ['anthropic-max', 'anthropic-max-external']) {
      for (const priceMode of ['group', 'official']) {
        const component = {
          ...pricing,
          setup(props, context) {
            const state = pricing.setup(props, context)
            state.activeCategory.value = 'anthropic'
            state.activeGroupId.value = groupId
            state.priceMode.value = priceMode
            return state
          },
        }
        const html = await renderToString(createSSRApp(component))
        const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
          .map(([row]) => row)
          .filter((row) => row.includes('class="model-id-cell"'))
        const ids = rows.map((row) => row.match(/<strong>(claude-[^<]+)<\/strong>/)[1])

        assert.deepEqual(ids.slice(0, 3), ['claude-fable-5-2', 'claude-fable-5-1', 'claude-opus-5-5'])
        assert.equal(ids.filter((id) => id === 'claude-fable-5-2').length, 1)
        assert.ok(rows[0].includes('aria-label="复制 claude-fable-5-2"'))
        const priceClass = priceMode === 'group' ? 'group-price' : 'official-price'
        const amounts = [...rows[0].matchAll(new RegExp(`<strong class="${priceClass}">([^<]+)<`, 'g'))]
          .map((match) => match[1])
        assert.deepEqual(amounts, expectedPrices[priceMode], `${groupId}/${priceMode}`)
        assert.doesNotMatch(rows[0], /NaN|价格待确认|此分组无/)
      }
    }
  } finally {
    await server.close()
  }
})

test('renders MiniMax M3 once with both RMB context tiers and the exact installer ID', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const expected = {
      group: ['¥0.95', '¥1.89', '¥3.78', '¥7.56', '¥0.19', '¥0.38', '¥4.73', '¥9.45'],
      official: ['¥2.10', '¥4.20', '¥8.40', '¥16.80', '¥0.42', '¥0.84', '¥10.50', '¥21.00'],
    }
    for (const priceMode of ['group', 'official']) {
      const component = {
        ...pricing,
        setup(props, context) {
          const state = pricing.setup(props, context)
          state.activeCategory.value = 'minimax'
          state.activeGroupId.value = 'minimax'
          state.priceMode.value = priceMode
          return state
        },
      }
      const html = await renderToString(createSSRApp(component))
      const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
        .map(([row]) => row)
        .filter((row) => row.includes('class="model-id-cell"'))

      assert.equal(rows.length, 1)
      const [row] = rows
      assert.ok(row.includes('<strong>minimax-m3</strong>'))
      assert.equal([...row.matchAll(/aria-label="复制 minimax-m3"/g)].length, 1)
      const labels = [...row.matchAll(/<span class="context-tier-label">([^<]+)<\/span>/g)].map((match) => match[1])
      assert.deepEqual(labels, Array(4).fill(['输入 ≤ 512K tokens', '输入 &gt; 512K tokens']).flat())
      const priceClass = priceMode === 'group' ? 'group-price' : 'official-price'
      const amounts = [...row.matchAll(new RegExp(`<strong class="${priceClass}">([^<]+)<`, 'g'))]
        .map((match) => match[1])
      assert.deepEqual(amounts, expected[priceMode])
      assert.doesNotMatch(html, /NaN|价格待确认|official-usd/)
      if (priceMode === 'group') {
        assert.match(html, /0\.45 倍率/)
        assert.match(html, /4\.5折/)
      }
    }
  } finally {
    await server.close()
  }
})

test('renders Haiku 5.5 once with both context prices in the same row', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const expectedGroupPrices = new Map([
      ['anthropic-0.49', ['¥0.055', '¥0.28', '¥0.28', '¥1.38', '¥0.0055', '¥0.0275', '¥0.33', '¥1.65']],
      ['anthropic-max', ['¥0.15', '¥0.75', '¥0.75', '¥3.75', '¥0.015', '¥0.075', '¥0.90', '¥4.50']],
      ['anthropic-max-external', ['¥0.15', '¥0.75', '¥0.75', '¥3.75', '¥0.015', '¥0.075', '¥0.90', '¥4.50']],
    ])
    const expectedOfficialPrices = ['¥0.70', '¥3.50', '¥3.50', '¥17.50', '¥0.07', '¥0.35', '¥4.20', '¥21.00']

    for (const [groupId, expectedPrices] of expectedGroupPrices) {
      for (const priceMode of ['group', 'official']) {
        const component = {
          ...pricing,
          setup(props, context) {
            const state = pricing.setup(props, context)
            state.activeCategory.value = 'anthropic'
            state.activeGroupId.value = groupId
            state.priceMode.value = priceMode
            return state
          },
        }
        const html = await renderToString(createSSRApp(component))
        const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
          .map(([row]) => row)
          .filter((row) => row.includes('<strong>claude-haiku-5-5</strong>'))

        assert.equal(rows.length, 1, `${groupId}/${priceMode} should show a single model row`)
        const [row] = rows
        assert.equal([...row.matchAll(/aria-label="复制 claude-haiku-5-5"/g)].length, 1)
        assert.match(row, /按单次请求的输入 tokens 数分档；输入、输出和缓存读取均按对应档计费/)
        const labels = [...row.matchAll(/<span class="context-tier-label">([^<]+)<\/span>/g)].map((match) => match[1])
        assert.deepEqual(labels, Array(4).fill(['输入 ≤ 10 万 tokens', '输入 &gt; 10 万 tokens']).flat())

        const priceClass = priceMode === 'group' ? 'group-price' : 'official-price'
        const amounts = [...row.matchAll(new RegExp(`<strong class="${priceClass}">([^<]+)<`, 'g'))]
          .map((match) => match[1])
        assert.deepEqual(amounts, priceMode === 'group' ? expectedPrices : expectedOfficialPrices)

        if (priceMode === 'official') {
          const dollars = [...row.matchAll(/<span class="official-usd">([^<]+)<\/span>/g)]
            .map((match) => match[1].trim())
          assert.deepEqual(dollars, ['$0.1', '$0.5', '$0.5', '$2.5', '$0.01', '$0.05', '$0.60', '$3.00'])
        }
      }
    }
  } finally {
    await server.close()
  }
})

test('labels every GPT price cell so phone cards show input, output, cache and total', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const labels = ['输入价格', '输出价格', '缓存读取', '输入 + 输出合计']

    for (const groupId of ['pro-plus', 'gpt-0.18', 'full', 'gpt-0.35', 'gpt-ultrafast']) {
      for (const priceMode of ['group', 'official']) {
        const component = {
          ...pricing,
          setup(props, context) {
            const state = pricing.setup(props, context)
            state.activeGroupId.value = groupId
            state.priceMode.value = priceMode
            return state
          },
        }
        const html = await renderToString(createSSRApp(component))
        const headers = [...html.matchAll(/<th scope="col">([^<]+)<\/th>/g)].map((match) => match[1])
        assert.deepEqual(headers, ['模型 ID', ...labels, '节省幅度'])
        const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
          .map(([row]) => row)
          .filter((row) => row.includes('class="model-id-cell"'))

        assert.equal(rows.length, 11, `${groupId}/${priceMode}`)
        for (const row of rows) {
          if (row.includes('本站不提供 Luna')) continue
          const cells = [...row.matchAll(/<td class="pricing-cell-price" data-label="([^"]+)">([\s\S]*?)<\/td>/g)]
          assert.deepEqual(cells.map((match) => match[1]), labels, `${groupId}/${priceMode}`)
          const priceClass = priceMode === 'group' ? 'group-price' : 'official-price'
          for (const [, , cell] of cells) assert.match(cell, new RegExp(`class="${priceClass}">¥[0-9.]+<`))
          assert.match(row, /class="pricing-cell-saving"/)
        }
      }
    }
  } finally {
    await server.close()
  }
})

test('shows Nano Banana 3 native async and all four sizes at one per-image price', async () => {
  const server = await createServer({ configFile: false, plugins: [vue()], server: { middlewareMode: true }, appType: 'custom' })
  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const html = await renderToString(createSSRApp({
      ...pricing,
      setup(props, context) {
        const state = pricing.setup(props, context)
        state.setCategory('image')
        return state
      },
    }))
    const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)].map(([row]) => row)
    for (const [id, price] of [
      ['nano-banana-3', '¥0.195'],
      ['nano-banana-2.1', '¥0.16'],
      ['nano-banana-2', '¥0.16'],
      ['nano-banana-pro', '¥0.25'],
      ['grok-imagine-image-2.0', '¥0.10'],
    ]) {
      const matches = rows.filter((row) => row.includes(`aria-label="复制 ${id}"`))
      assert.equal(matches.length, 1, id)
      assert.ok(matches[0].includes(`<strong class="group-price">${price}</strong>`), id)
      assert.match(matches[0], /class="price-unit">\/ 张</)
      if (id.startsWith('nano-banana-')) {
        assert.ok(matches[0].includes(`/v1beta/models/${id}:generateContent/async`), id)
        assert.doesNotMatch(matches[0], /\/v1\/responses/)
      }
      if (id === 'nano-banana-3') {
        assert.match(matches[0], /1K \/ 2K \/ 4K \/ 8K/)
        assert.match(matches[0], /四档同价/)
        assert.equal((matches[0].match(/class="group-price"/g) ?? []).length, 1, id)
      }
    }
  } finally {
    await server.close()
  }
})

test('video category renders sale prices, official discounts and reference limits without leaving the page', async () => {
  const server = await createServer({
    configFile: false,
    plugins: [vue()],
    server: { middlewareMode: true },
    appType: 'custom',
  })

  try {
    const { default: pricing } = await server.ssrLoadModule('/docs/.vitepress/theme/components/ModelPricing.vue')
    const { VIDEO_MODELS } = await server.ssrLoadModule('/docs/.vitepress/theme/components/model-pricing-data.mjs')
    const html = await renderToString(createSSRApp({
      ...pricing,
      setup(props, context) {
        const state = pricing.setup(props, context)
        state.setCategory('video')
        return state
      },
    }))
    assert.match(html, /<h2>视频售价<\/h2>/)
    assert.match(html, /pricing-table--video/)
    const headers = [...html.matchAll(/<th scope="col">([^<]+)<\/th>/g)].map((match) => match[1])
    assert.deepEqual(headers, ['模型 ID', '参考图', '参考视频', '参考音频', '时长', '售价（人民币）'])
    // iframe 内嵌时主站链接会被浏览器拦截，视频分类不得再跳主站。
    assert.doesNotMatch(html, /api\.usegoodai\.com|my-videos|video-catalog/)
    assert.doesNotMatch(html.replace('低成本视频创作', ''), /成本|采购|NaN|undefined/)
    assert.equal((html.match(/class="video-price-line"/g) ?? []).length, 48)
    assert.equal((html.match(/class="video-example"/g) ?? []).length, 30)
    assert.equal((html.match(/官方 ¥/g) ?? []).length, 16)
    assert.equal((html.match(/参考 5 秒/g) ?? []).length, 12)
    assert.doesNotMatch(html, /无可比官价，暂无同条件公开价/)
    assert.equal((html.match(/暂无官方资料/g) ?? []).length, 0)
    assert.match(html, /href="\/video#model-specs">查看视频生成教程/)

    const rows = [...html.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
      .map(([row]) => row)
      .filter((row) => row.includes('class="video-model-id"'))
    assert.equal(rows.length, VIDEO_MODELS.length)
    const rowFor = (id) => rows.find((row) => row.includes(`class="video-model-id">${id}<`))
    for (const model of VIDEO_MODELS) assert.ok(rowFor(model.id), model.id)

    assert.equal(rows.length, 16)
    for (const note of ['多素材联合创作', '长视频更划算', '短视频创作', '一次直出最长45秒', '低成本视频创作']) {
      assert.equal(rows.filter((row) => row.includes(note)).length, 1, note)
    }
    assert.doesNotMatch(html, /omni|未实测|已验证|上游|供应商/i)
    const wan = rowFor('wan3.0(10图5音频/2-30秒/480P-720P-1080P/按秒)')
    assert.match(wan, /¥0\.27<\/strong><span class="price-unit">\/ 秒/)
    assert.match(wan, /¥0\.48<\/strong>/)
    assert.match(wan, /官方 ¥0\.60/)
    assert.match(wan, /8\.0折/)
    assert.match(wan, /data-label="参考图">最多 10 张</)
    assert.match(wan, /data-label="参考视频">不支持</)
    assert.doesNotMatch(wan, /参考视频不另收费|有视频参考/)

    const mini = rowFor('seedance2.0-mini(全参/9图3视频3音频/5-12秒/480P/按秒)')
    assert.match(mini, /¥0\.208<\/strong>/)
    assert.match(mini, /参考视频不另收费.*参考 5 秒.*本站 ¥1\.04\/条.*官价约 ¥1\.41\/条.*7\.4折/s)
    assert.equal(rowFor('seedance2.5(满血/30图10视频10音频/5-30秒/1080P/按秒)'), undefined)
    assert.equal(rowFor('seedance2.5-flash(过人脸/10图5视频5音频/18-30秒/720P/按次)'), undefined)
    const fast720 = rowFor('seedance2.0-fast(9图3视频3音频/4-15秒/720P/按秒)')
    assert.match(fast720, /出片 ¥0\.56\/秒 \+ 参考 ¥0\.26\/秒/)
    const sd = rowFor('seedance2.5(30图10视频10音频/4-30秒/480P-720P-1080P/按秒)')
    assert.match(sd, /无视频参考.*¥0\.504.*¥1\.134.*¥2\.8065.*有视频参考/s)
    assert.match(sd, /5 秒示例.*16:9.*参考 5 秒.*本站 ¥8\.163\/条.*官价约 ¥9\.07\/条.*9折/s)
    assert.match(sd, /480p.*¥0\.3627.*720p.*¥0\.8163.*1080p.*¥2\.01195/s)
    assert.match(sd, /（出片秒数 \+ 参考计费秒数）/)
    const perItem = rowFor('seedance2.0-fast(9图/无视频/5-15秒/480P-720P/按次)')
    assert.match(perItem, /¥3\.348.*15 秒示例.*本站 ¥3\.348\/条.*官价约 ¥5\.57\/条.*¥7\.20.*官价约 ¥11\.99\/条.*6折/s)
    assert.match(rowFor('vidu-q4(15图/无视频/5-10秒/720P-1080P/按次)'), /¥2\.375/)
    const muse2 = rowFor('muse-video-2.0')
    assert.match(muse2, /无视频参考.*720p.*¥0\.16<\/strong><span class="price-unit">\/ 秒.*有视频参考.*¥0\.16<\/strong>.*参考视频不另收费/s)
    assert.match(muse2, /data-label="参考图">最多 20 张（含首帧、尾帧）</)
    assert.match(muse2, /data-label="时长">4–30 秒</)
    assert.match(muse2, /素材合计最多 26 份，带参考视频时最多 31 份/)
    assert.doesNotMatch(muse2, /官方|官价|折</)
    const h3 = rowFor('minimax-h3(9图3视频3音频/5-15秒/768P/按秒)')
    assert.match(h3, /¥0\.48.*参考视频不另收费/s)
    assert.match(h3, /官方 ¥0\.50\/秒.*9\.6折.*参考 5 秒.*本站 ¥2\.40\/条.*官价约 ¥5\.00\/条.*4\.8折/s)
    assert.doesNotMatch(h3, /标准版/)
    for (const pausedId of [
      'seedance2.0(原生过真人/9图3视频3音频/5-15秒/480P、720P/按秒)',
      'seedance2.5(原生过真人/30图10视频10音频/5-30秒/480P、720P/按秒)',
    ]) {
      assert.equal(rowFor(pausedId), undefined)
    }
    const muse = rowFor('muse-video')
    assert.match(muse, /¥2\.6325<\/strong><span class="price-unit">\/ 条/)
    assert.match(muse, /60 秒视频约 4\.74 元，平均每秒不到 8 分钱，比本站 10 秒档每秒便宜 43\.75%。/)
    const musePrices = [...muse.matchAll(/class="image-size-label">(\d+ 秒)<\/span>.*?官方 (¥[\d.]+\/条)<\/span><span class="saving-badge">([\d.]+折)<\/span>/gs)]
    assert.deepEqual(musePrices.map((match) => match.slice(1)), [
      ['10 秒', '¥3.30/条', '4.3折'],
      ['20 秒', '¥6.60/条', '3.5折'],
      ['30 秒', '¥9.90/条', '2.7折'],
      ['40 秒', '¥13.20/条', '2.5折'],
      ['50 秒', '¥16.50/条', '2.4折'],
      ['60 秒', '¥19.80/条', '2.4折'],
    ])
    const pro = rowFor('seedance2.5-pro(过人脸/30图10音频/4-30秒/720P/按秒)')
    assert.match(pro, /30 秒示例.*本站 ¥31\.80\/条.*官价约 ¥45\.36\/条.*7折/s)
    assert.match(pro, /data-label="参考视频">不支持</)
    assert.equal(rowFor('seedance2.5-pro(全参/过人脸/30图10视频10音频/4-30秒/720P/按秒)'), undefined)

    const imageHtml = await renderToString(createSSRApp({
      ...pricing,
      setup(props, context) {
        const state = pricing.setup(props, context)
        state.setCategory('video')
        state.setCategory('image')
        return state
      },
    }))
    assert.match(imageHtml, /价格列表/)
    assert.match(imageHtml, /pricing-table--image/)
    assert.match(imageHtml, /分组价按人民币 \/ 张显示/)
    assert.match(imageHtml, /复制 gpt-image-2\.6-flare/)
    const grokRow = [...imageHtml.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
      .map(([row]) => row)
      .find((row) => row.includes('复制 grok-imagine-image-2.0'))
    assert.ok(grokRow, 'renders the new Grok model and copy button')
    assert.match(grokRow, /class="image-model-id">grok-imagine-image-2\.0</)
    assert.match(grokRow, /文生图 1K \/ 2K \/ 4K；修图不传尺寸/)
    assert.doesNotMatch(imageHtml, /复制 gpt-image-2-adobe/)
    assert.match(imageHtml, /muse-tts：0\.138 元\/次/)
    assert.match(grokRow, /¥0\.10/)
    const museImageRow = [...imageHtml.matchAll(/<tr\b[^>]*>[\s\S]*?<\/tr>/g)]
      .map(([row]) => row)
      .find((row) => row.includes('复制 muse-image-2.0'))
    assert.ok(museImageRow, 'renders Muse Image 2.0')
    assert.match(museImageRow, /¥0\.15/)
    assert.match(museImageRow, /各尺寸同价/)
    assert.doesNotMatch(imageHtml, /复制 grok-imagine-image"|复制 grok-imagine-image-quality"/)
    assert.doesNotMatch(imageHtml, /video-catalog-entry|NaN/)
  } finally {
    await server.close()
  }
})
