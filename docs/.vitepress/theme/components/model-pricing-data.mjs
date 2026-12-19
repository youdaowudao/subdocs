export const EXCHANGE_RATE = 7

export const DEEPSEEK_PRICE_PERIODS = {
  offPeak: '空闲时段（其余时间）',
  peak: '高峰时段（北京时间周一至周五 09:00-12:00、14:00-18:00）',
}

const GPT_MODEL_IDS = [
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
]

const GEMINI_MODEL_IDS = [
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
]

const ANTHROPIC_OPUS_MODEL_IDS = [
  'claude-opus-5-5',
  'claude-opus-5',
  'claude-opus-4-8',
  'claude-opus-4-7',
  'claude-opus-4-6',
  'claude-opus-4-5-20251101',
]

const ANTHROPIC_MAIN_MODEL_IDS = [
  ...ANTHROPIC_OPUS_MODEL_IDS,
  'claude-sonnet-5-5',
  'claude-sonnet-5',
  'claude-sonnet-4-6',
  'claude-haiku-4-5-20251001',
  'claude-fable-5',
]

const ANTHROPIC_STANDARD_MODEL_IDS = [
  'claude-fable-5-2',
  'claude-fable-5-1',
  'claude-opus-5-5',
  'claude-opus-5',
  'claude-opus-4-8',
  'claude-opus-4-7',
  'claude-opus-4-6',
  'claude-opus-4-5',
  'claude-sonnet-5-5',
  'claude-sonnet-5',
  'claude-sonnet-4-6',
  'claude-haiku-5-5',
  'claude-haiku-4-5',
  'claude-fable-5',
]

const CC_MAX_MODEL_IDS = [
  'claude-fable-5-2',
  'claude-fable-5-1',
  ...ANTHROPIC_OPUS_MODEL_IDS,
  'claude-sonnet-5-5',
  'claude-sonnet-5',
  'claude-sonnet-4-6',
  'claude-sonnet-4-5-20250929',
  'claude-haiku-5-5',
  'claude-haiku-4-5-20251001',
  'claude-fable-5',
]

const OPENAI_ICON = '<path fill="currentColor" d="M22.282 9.821a6 6 0 0 0-.516-4.91a6.05 6.05 0 0 0-6.51-2.9A6.065 6.065 0 0 0 4.981 4.18a6 6 0 0 0-3.998 2.9a6.05 6.05 0 0 0 .743 7.097a5.98 5.98 0 0 0 .51 4.911a6.05 6.05 0 0 0 6.515 2.9A6 6 0 0 0 13.26 24a6.06 6.06 0 0 0 5.772-4.206a6 6 0 0 0 3.997-2.9a6.06 6.06 0 0 0-.747-7.073M13.26 22.43a4.48 4.48 0 0 1-2.876-1.04l.141-.081l4.779-2.758a.8.8 0 0 0 .392-.681v-6.737l2.02 1.168a.07.07 0 0 1 .038.052v5.583a4.504 4.504 0 0 1-4.494 4.494M3.6 18.304a4.47 4.47 0 0 1-.535-3.014l.142.085l4.783 2.759a.77.77 0 0 0 .78 0l5.843-3.369v2.332a.08.08 0 0 1-.033.062L9.74 19.95a4.5 4.5 0 0 1-6.14-1.646M2.34 7.896a4.5 4.5 0 0 1 2.366-1.973V11.6a.77.77 0 0 0 .388.677l5.815 3.354l-2.02 1.168a.08.08 0 0 1-.071 0l-4.83-2.786A4.504 4.504 0 0 1 2.34 7.872zm16.597 3.855l-5.833-3.387L15.119 7.2a.08.08 0 0 1 .071 0l4.83 2.791a4.494 4.494 0 0 1-.676 8.105v-5.678a.79.79 0 0 0-.407-.667m2.01-3.023l-.141-.085l-4.774-2.782a.78.78 0 0 0-.785 0L9.409 9.23V6.897a.07.07 0 0 1 .028-.061l4.83-2.787a4.5 4.5 0 0 1 6.68 4.66zm-12.64 4.135l-2.02-1.164a.08.08 0 0 1-.038-.057V6.075a4.5 4.5 0 0 1 7.375-3.453l-.142.08L8.704 5.46a.8.8 0 0 0-.393.681zm1.097-2.365l2.602-1.5l2.607 1.5v2.999l-2.597 1.5l-2.607-1.5Z"/>'
const CLAUDE_CODE_ICON = '<path fill="#D97757" fill-rule="nonzero" d="M4.709 15.955l4.72-2.647.08-.23-.08-.128H9.2l-.79-.048-2.698-.073-2.339-.097-2.266-.122-.571-.121L0 11.784l.055-.352.48-.321.686.06 1.52.103 2.278.158 1.652.097 2.449.255h.389l.055-.157-.134-.098-.103-.097-2.358-1.596-2.552-1.688-1.336-.972-.724-.491-.364-.462-.158-1.008.656-.722.881.06.225.061.893.686 1.908 1.476 2.491 1.833.365.304.145-.103.019-.073-.164-.274-1.355-2.446-1.446-2.49-.644-1.032-.17-.619a2.97 2.97 0 0 1-.104-.729L6.283.134 6.696 0l.996.134.42.364.62 1.414 1.002 2.229 1.555 3.03.456.898.243.832.091.255h.158V9.01l.128-1.706.237-2.095.23-2.695.08-.76.376-.91.747-.492.584.28.48.685-.067.444-.286 1.851-.559 2.903-.364 1.942h.212l.243-.242.985-1.306 1.652-2.064.73-.82.85-.904.547-.431h1.033l.76 1.129-.34 1.166-1.064 1.347-.881 1.142-1.264 1.7-.79 1.36.073.11.188-.02 2.856-.606 1.543-.28 1.841-.315.833.388.091.395-.328.807-1.969.486-2.309.462-3.439.813-.042.03.049.061 1.549.146.662.036h1.622l3.02.225.79.522.474.638-.079.485-1.215.62-1.64-.389-3.829-.91-1.312-.329h-.182v.11l1.093 1.068 2.006 1.81 2.509 2.33.127.578-.322.455-.34-.049-2.205-1.657-.851-.747-1.926-1.62h-.128v.17l.444.649 2.345 3.521.122 1.08-.17.353-.608.213-.668-.122-1.374-1.925-1.415-2.167-1.143-1.943-.14.08-.674 7.254-.316.37-.729.28-.607-.461-.322-.747.322-1.476.389-1.924.315-1.53.286-1.9.17-.632-.012-.042-.14.018-1.434 1.967-2.18 2.945-1.726 1.845-.414.164-.717-.37.067-.662.401-.589 2.388-3.036 1.44-1.882.93-1.086-.006-.158h-.055L4.132 18.56l-1.13.146-.487-.456.061-.746.231-.243 1.908-1.312-.006.006z"/>'
const X_ICON = '<path fill="#141413" d="M14.234 10.162L22.977 0h-2.072l-7.591 8.824L7.251 0H.258l9.168 13.343L.258 24H2.33l8.016-9.318L16.749 24h6.993zm-2.837 3.299l-.929-1.329L3.076 1.56h3.182l5.965 8.532l.929 1.329l7.754 11.09h-3.182z"/>'
const GEMINI_ICON = '<path fill="#8E75B2" d="M11.04 19.32Q12 21.51 12 24q0-2.49.93-4.68q.96-2.19 2.58-3.81t3.81-2.55Q21.51 12 24 12q-2.49 0-4.68-.93a12.3 12.3 0 0 1-3.81-2.58a12.3 12.3 0 0 1-2.58-3.81Q12 2.49 12 0q0 2.49-.96 4.68q-.93 2.19-2.55 3.81a12.3 12.3 0 0 1-3.81 2.58Q2.49 12 0 12q2.49 0 4.68.96q2.19.93 3.81 2.55t2.55 3.81"/>'
export const TEXT_GROUPS = [
  {
    id: 'pro-plus',
    name: 'GPT Plus 特惠分组（最近不稳定）',
    multiplier: 0.095,
    description: '低价入口，最近不稳定',
    modelIds: GPT_MODEL_IDS,
  },
  {
    id: 'gpt-0.18',
    name: 'GPT Pro / Plus 混池分组',
    multiplier: 0.145,
    description: '适合日常对话、普通代码和大多数任务',
    modelIds: GPT_MODEL_IDS,
  },
  {
    id: 'gpt-astra-0.18',
    name: 'GPT 6.3 Astra 分组0.18',
    multiplier: 0.18,
    description: '适合复杂编程和长程任务',
    modelIds: ['gpt-6.3-astra'],
  },
  {
    id: 'full',
    name: 'GPT 正价 Pro 满血分组',
    multiplier: 0.26,
    description: '完整能力，适合重要任务',
    modelIds: GPT_MODEL_IDS,
  },
  {
    id: 'gpt-0.35',
    name: 'GPT VIP 分组',
    multiplier: 0.35,
    description: 'VIP 分组，GPT 模型按 0.35 倍率计费',
    modelIds: GPT_MODEL_IDS,
  },
  {
    id: 'gpt-ultrafast',
    name: 'GPT UltraFast 分组',
    multiplier: 0.55,
    description: 'Pro 50X，UltraFast 模式默认开启',
    modelIds: GPT_MODEL_IDS,
  },
  {
    id: 'anthropic-main',
    name: 'Anthropic 低价分组1M上下文 缓存高',
    multiplier: 0.16,
    description: '复杂架构设计推荐 Opus 5，日常任务推荐 Sonnet 5',
    modelIds: ANTHROPIC_MAIN_MODEL_IDS,
    unavailableModels: { 'claude-fable-5': '此分组无 Fable 5' },
  },
  {
    id: 'anthropic-0.49',
    name: '主力分组',
    multiplier: 0.55,
    description: '适合 Claude Code 和 Claude Desktop 日常任务',
    modelIds: ANTHROPIC_STANDARD_MODEL_IDS,
  },
  {
    id: 'anthropic-max',
    name: 'CC MAX 满血版本',
    multiplier: 1.5,
    description: '满血高性能档，价格较高，重大任务使用',
    modelIds: CC_MAX_MODEL_IDS,
  },
  {
    id: 'anthropic-max-external',
    name: 'CC MAX 外接分组',
    multiplier: 1.5,
    description: '允许外接调用，满血高性能档，价格较高，重大任务使用',
    modelIds: CC_MAX_MODEL_IDS,
  },
  {
    id: 'grok-free',
    name: 'free号池',
    multiplier: 0.1,
    description: '低价号池，适合日常对话、搜索和工具调用',
    modelIds: ['grok-4.7', 'grok-4.6', 'grok-4.5'],
  },
  {
    id: 'grok-4.5',
    name: 'heavy号池',
    multiplier: 0.3,
    description: '速度比 GPT Pro / Plus 混池分组更快，风控相对低，支持实时搜索和工具调用',
    modelIds: ['grok-4.7', 'grok-4.6', 'grok-4.5'],
  },
  {
    id: 'gemini-antigravity',
    name: 'Gemini 分组（反重力 Antigravity 反代，不稳定待维修）',
    multiplier: 1,
    description: '适合 Antigravity、代理式编程和 Gemini 模型测试',
    modelIds: GEMINI_MODEL_IDS,
  },
  {
    id: 'gemini-per-request',
    name: 'gemini按次',
    multiplier: 1,
    description: '每次请求按所选模型的固定美元价格计费',
    perRequestModels: [
      { id: 'gemini-3.8-flash', usdPerRequest: 0.05 },
      { id: 'gemini-4-hydrogen', usdPerRequest: 0.08 },
      { id: 'gemini-3.1-pro-preview', priceNotice: '未上线' },
      { id: 'gemini-4-argon', priceNotice: '未上线' },
      { id: 'gemini-4-neon', priceNotice: '未上线' },
      { id: 'gemini-4-carbon', priceNotice: '未上线' },
    ],
  },
  {
    id: 'deepseek',
    name: 'DeepSeek 分组',
    multiplier: 0.45,
    currency: 'cny',
    description: 'V4.1 Flash、V4.1 Flash 1017、V4 Flash 与 Pro 统一分组，高峰时段为北京时间周一至周五 09:00-12:00、14:00-18:00，其余为空闲时段',
    modelIds: ['deepseek-flash', 'deepseek-v4.1-flash-1017', 'deepseek-v4-flash', 'deepseek-v4-pro-0813'],
  },
  {
    id: 'domestic',
    name: '国产之光',
    multiplier: 0.45,
    currency: 'cny',
    description: '限制相对 GPT 更宽，可用于逆向等场景',
    modelIds: ['glm-5.3-flash', 'glm-5.3'],
  },
  {
    id: 'qwen',
    name: 'Qwen 千问分组',
    multiplier: 0.45,
    currency: 'cny',
    description: 'Max 用于复杂编程与专业任务，Flash 用于高频调用；按百炼北京地域原价和普通缓存命中价计算',
    modelIds: ['qwen3.8-max', 'qwen3.8-flash', 'qwen3.7-max'],
  },
  {
    id: 'kimi',
    name: 'Kimi 分组',
    multiplier: 0.45,
    currency: 'cny',
    description: 'K3 系列适合长程编程、知识工作和深度推理',
    modelIds: ['kimi-k3.1-pro', 'kimi-k3'],
  },
  {
    id: 'minimax',
    name: 'MiniMax 分组',
    multiplier: 0.45,
    currency: 'cny',
    description: 'M3 适合编程、长程任务和多模态理解；按国内标准服务现行官方价计算，输入超过 512K tokens 时使用长上下文价格',
    modelIds: ['minimax-m3'],
  },
  {
    id: 'mimo',
    name: '小米 MiMo 分组',
    multiplier: 0.45,
    currency: 'cny',
    description: 'Pro 用于复杂长程任务，Flash 用于高频多模态任务；按国内实时调用原价计算',
    modelIds: ['mimo-v2.6-flash'],
  },
  {
    id: 'hunyuan',
    name: '腾讯混元分组',
    multiplier: 0.45,
    currency: 'cny',
    description: '适合长程编程、复杂任务和工具调用',
    modelIds: ['hy4-preview'],
  },
]

// 视频售价（2026-12-16，文档 0.1.70）。
// prices 和 referencePrices 分别对应主站不带、带参考视频的可售规格。
// official 含 outputSeconds 时按该示例整单比价。unavailable 与未提供对照的 null 分开显示。
export const VIDEO_GROUP = {
  id: 'video',
  name: '专门画图分组（视频）',
  description: '更新于 2026-12-16。先按是否上传参考视频选价，再看分辨率和时长。示例折扣只适用于标明的画幅和时长。',
}

export const VIDEO_MODELS = [
  {
    "id": "seedance2.5(30图10视频10音频/4-30秒/480P-720P-1080P/按秒)",
    "description": "支持多素材联合创作，最高1080P、30秒直出。以16∶9出片5秒、不带参考视频为例，约为官方价的7.5折。",
    "billing": "second",
    "images": "最多 30 张",
    "videos": "最多 10 段",
    "audios": "最多 10 段",
    "duration": "4–30 秒",
    "materialNote": "参考视频合计最多 30 秒",
    "prices": [
      {
        "label": "480p",
        "cny": 0.504,
        "official": {"outputSeconds": 5, "aspectRatio": "16:9", "amount": 3.36, "discount": 7.5}
      },
      {
        "label": "720p",
        "cny": 1.134,
        "official": {"outputSeconds": 5, "aspectRatio": "16:9", "amount": 7.56, "discount": 7.5}
      },
      {
        "label": "1080p",
        "cny": 2.8065,
        "official": {"outputSeconds": 5, "aspectRatio": "16:9", "amount": 18.71, "discount": 7.5}
      }
    ],
    "referencePrices": [
      {
        "label": "480p",
        "cny": 0.3627,
        "referenceCny": 0.3627,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "aspectRatio": "16:9", "amount": 4.04, "discount": 9}
      },
      {
        "label": "720p",
        "cny": 0.8163,
        "referenceCny": 0.8163,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "aspectRatio": "16:9", "amount": 9.07, "discount": 9}
      },
      {
        "label": "1080p",
        "cny": 2.01195,
        "referenceCny": 2.01195,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "aspectRatio": "16:9", "amount": 22.36, "discount": 9}
      }
    ]
  },
  {
    "id": "seedance2.5(全参过人脸/30图10视频10音频/4-30秒/720P/按次)",
    "description": "长视频更划算｜4–30秒统一10元/条，参考视频不另收费。15秒约合0.67元/秒，30秒约合0.33元/秒。",
    "billing": "item",
    "images": "最多 30 张",
    "videos": "最多 10 段",
    "audios": "最多 10 段",
    "duration": "4–30 秒",
    "prices": [
      {
        "label": "720p",
        "cny": 10,
        "official": {"outputSeconds": 30, "aspectRatio": "16:9", "amount": 45.36, "discount": 2.2}
      }
    ],
    "referencePrices": [
      {
        "label": "720p",
        "cny": 10,
        "official": {"outputSeconds": 30, "referenceSeconds": 5, "aspectRatio": "16:9", "amount": 45.36, "discount": 2.2}
      }
    ]
  },
  {
    "id": "seedance2.5-pro(过人脸/30图10音频/4-30秒/720P/按秒)",
    "description": "Seedance 2.5 Pro 过人脸，720P，可配参考图和音频",
    "billing": "second",
    "images": "最多 30 张",
    "videos": "不支持",
    "audios": "最多 10 段",
    "duration": "4–30 秒",
    "prices": [
      {
        "label": "720p",
        "cny": 1.06,
        "official": {"outputSeconds": 30, "aspectRatio": "16:9", "amount": 45.36, "discount": 7}
      }
    ]
  },
  {
    "id": "seedance2.0-fast(9图3视频3音频/4-15秒/480P-720P/按秒)",
    "description": "短视频创作，480P无视频参考生成5秒仅需1.50元，支持多图、视频和音频参考。",
    "billing": "second",
    "images": "最多 9 张",
    "videos": "最多 3 段",
    "audios": "最多 3 段",
    "duration": "4–15 秒",
    "materialNote": "素材合计最多 12 份，参考视频合计最多 15 秒",
    "prices": [
      {
        "label": "480p",
        "cny": 0.3,
        "official": {"outputSeconds": 5, "aspectRatio": "16:9", "amount": 1.86, "discount": 8.1}
      },
      {
        "label": "720p",
        "cny": 0.56,
        "official": {"outputSeconds": 5, "aspectRatio": "16:9", "amount": 4, "discount": 7}
      }
    ],
    "referencePrices": [
      {
        "label": "480p",
        "cny": 0.2,
        "referenceCny": 0.2,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "aspectRatio": "16:9", "amount": 2.21, "discount": 9}
      },
      {
        "label": "720p",
        "cny": 0.56,
        "referenceCny": 0.26,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "aspectRatio": "16:9", "amount": 4.75, "discount": 8.6}
      }
    ]
  },
  {
    "id": "seedance2.0-fast(9图3视频3音频/4-15秒/720P/按秒)",
    "description": "Seedance 2.0 Fast，720P，参考视频总长不超过出片时长",
    "billing": "second",
    "images": "最多 9 张",
    "videos": "最多 3 段",
    "audios": "最多 3 段",
    "duration": "4–15 秒",
    "materialNote": "图、视频、音频合计最多 12 份",
    "prices": [
      {
        "label": "720p",
        "cny": 0.56,
        "official": {"outputSeconds": 5, "aspectRatio": "16:9", "amount": 4, "discount": 7}
      }
    ],
    "referencePrices": [
      {
        "label": "720p",
        "cny": 0.56,
        "referenceCny": 0.26,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "aspectRatio": "16:9", "amount": 4.75, "discount": 8.6}
      }
    ]
  },
  {
    "id": "seedance2.0-fast(9图/无视频/5-15秒/480P-720P/按次)",
    "description": "Seedance 2.0 Fast，5 至 15 秒内同一分辨率每条同价",
    "billing": "item",
    "images": "最多 9 张",
    "videos": "不支持",
    "audios": "不支持",
    "duration": "5–15 秒",
    "prices": [
      {
        "label": "480p",
        "cny": 3.348,
        "official": {"outputSeconds": 15, "aspectRatio": "16:9", "amount": 5.57, "discount": 6}
      },
      {
        "label": "720p",
        "cny": 7.2,
        "official": {"outputSeconds": 15, "aspectRatio": "16:9", "amount": 11.99, "discount": 6}
      }
    ]
  },
  {
    "id": "seedance2.0-fast(9图/5秒、10秒、15秒/720P/按次)",
    "description": "Seedance 2.0 Fast，720P，按 5、10、15 秒分档计价",
    "billing": "item",
    "images": "最多 9 张",
    "videos": "不支持",
    "audios": "不支持",
    "duration": "5、10、15 秒",
    "prices": [
      {
        "label": "5 秒",
        "cny": 3.9,
        "official": {"outputSeconds": 5, "aspectRatio": "16:9", "amount": 4, "discount": 9.8}
      },
      {
        "label": "10 秒",
        "cny": 6,
        "official": {"outputSeconds": 10, "aspectRatio": "16:9", "amount": 7.99, "discount": 7.5}
      },
      {
        "label": "15 秒",
        "cny": 8,
        "official": {"outputSeconds": 15, "aspectRatio": "16:9", "amount": 11.99, "discount": 6.7}
      }
    ]
  },
  {
    "id": "seedance2.0-mini(9图/无视频/5-15秒/480P-720P/按秒)",
    "description": "Seedance 2.0 Mini，文字或参考图生成视频",
    "billing": "second",
    "images": "最多 9 张",
    "videos": "不支持",
    "audios": "不支持",
    "duration": "5–15 秒",
    "prices": [
      {
        "label": "480p",
        "cny": 0.18,
        "official": {"outputSeconds": 5, "aspectRatio": "16:9", "amount": 1.16, "discount": 7.8}
      },
      {
        "label": "720p",
        "cny": 0.38,
        "official": {"outputSeconds": 5, "aspectRatio": "16:9", "amount": 2.48, "discount": 7.7}
      }
    ]
  },
  {
    "id": "seedance2.0-mini(全参/9图3视频3音频/5-12秒/480P/按秒)",
    "description": "Seedance 2.0 Mini，480P，支持图、视频和音频",
    "billing": "second",
    "images": "最多 9 张",
    "videos": "最多 3 段",
    "audios": "最多 3 段",
    "duration": "5–12 秒",
    "prices": [
      {
        "label": "480p",
        "cny": 0.208,
        "official": {"outputSeconds": 5, "aspectRatio": "16:9", "amount": 1.16, "discount": 9}
      }
    ],
    "referencePrices": [
      {
        "label": "480p",
        "cny": 0.208,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "aspectRatio": "16:9", "amount": 1.41, "discount": 7.4}
      }
    ]
  },
  {
    "id": "happywan(30图10视频10音频/2-45秒/480P-720P-1080P/按秒)",
    "description": "一次直出最长45秒，支持图片、视频、音频联合参考，适合多素材创作和长镜头制作。",
    "billing": "second",
    "images": "最多 30 张",
    "videos": "最多 10 段",
    "audios": "最多 10 段",
    "duration": "2–45 秒",
    "materialNote": "参考视频合计最多 30 秒",
    "prices": [
      {
        "label": "480p",
        "cny": 0.24,
        "official": {"amount": 0.3, "discount": 8}
      },
      {
        "label": "720p",
        "cny": 0.48,
        "official": {"amount": 0.6, "discount": 8}
      },
      {
        "label": "1080p",
        "cny": 0.96,
        "official": {"amount": 1.2, "discount": 8}
      }
    ],
    "referencePrices": [
      {
        "label": "480p",
        "cny": 0.27,
        "referenceCny": 0.27,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "amount": 3, "discount": 9}
      },
      {
        "label": "720p",
        "cny": 0.54,
        "referenceCny": 0.54,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "amount": 6, "discount": 9}
      },
      {
        "label": "1080p",
        "cny": 1.08,
        "referenceCny": 1.08,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "amount": 12, "discount": 9}
      }
    ]
  },
  {
    "id": "wan3.0(10图5音频/2-30秒/480P-720P-1080P/按秒)",
    "description": "Wan 3.0，支持参考图和音频，最长 30 秒",
    "billing": "second",
    "images": "最多 10 张",
    "videos": "不支持",
    "audios": "最多 5 段",
    "duration": "2–30 秒",
    "prices": [
      {
        "label": "480p",
        "cny": 0.27,
        "official": {"amount": 0.3, "discount": 9}
      },
      {
        "label": "720p",
        "cny": 0.48,
        "official": {"amount": 0.6, "discount": 8}
      },
      {
        "label": "1080p",
        "cny": 0.96,
        "official": {"amount": 1.2, "discount": 8}
      }
    ]
  },
  {
    "id": "vidu-q4(15图/无视频/5-10秒/720P-1080P/按次)",
    "description": "Vidu Q4，5 至 10 秒内同一分辨率每条同价",
    "billing": "item",
    "images": "最多 15 张",
    "videos": "不支持",
    "audios": "不支持",
    "duration": "5–10 秒",
    "prices": [
      {
        "label": "720p",
        "cny": 2,
        "official": {"outputSeconds": 10, "amount": 5, "discount": 4}
      },
      {
        "label": "1080p",
        "cny": 2.375,
        "official": {"outputSeconds": 10, "amount": 5, "discount": 4.8}
      }
    ]
  },
  {
    "id": "minimax-h3(9图3视频3音频/5-15秒/768P/按秒)",
    "description": "MiniMax H3，768P，5 至 15 秒",
    "billing": "second",
    "images": "最多 9 张",
    "videos": "最多 3 段",
    "audios": "最多 3 段",
    "duration": "5–15 秒",
    "materialNote": "图、视频、音频合计最多 12 份",
    "prices": [
      {
        "label": "768p",
        "cny": 0.48,
        "official": {"amount": 0.5, "discount": 9.6}
      }
    ],
    "referencePrices": [
      {
        "label": "768p",
        "cny": 0.48,
        "official": {"outputSeconds": 5, "referenceSeconds": 5, "amount": 5, "discount": 4.8}
      }
    ]
  },
  {
    "id": "grok-imagine-video-1.5",
    "description": "低成本视频创作，480P生成5秒仅需0.72元，支持首尾帧控制，适合批量尝试不同创意。",
    "billing": "second",
    "images": "最多 14 张（含首帧、尾帧）",
    "videos": "不支持",
    "audios": "不支持",
    "duration": "1–15 秒",
    "prices": [
      {
        "label": "480p",
        "cny": 0.144,
        "official": {"amount": 0.534, "discount": 2.7}
      },
      {
        "label": "720p",
        "cny": 0.192,
        "official": {"amount": 0.934, "discount": 2.1}
      },
      {
        "label": "1080p",
        "cny": 0.3,
        "official": {"amount": 1.668, "discount": 1.8}
      }
    ]
  },
  {
    "id": "muse-video",
    "description": "60 秒视频约 4.74 元，平均每秒不到 8 分钱，比本站 10 秒档每秒便宜 43.75%。",
    "billing": "item",
    "images": "最多 4 张（含首帧、尾帧）",
    "videos": "不支持",
    "audios": "不支持",
    "duration": "10、20、30、40、50、60 秒",
    "prices": [
      {
        "label": "10 秒",
        "cny": 1.404,
        "official": {"amount": 3.3, "discount": 4.3}
      },
      {
        "label": "20 秒",
        "cny": 2.28,
        "official": {"amount": 6.6, "discount": 3.5}
      },
      {
        "label": "30 秒",
        "cny": 2.6325,
        "official": {"amount": 9.9, "discount": 2.7}
      },
      {
        "label": "40 秒",
        "cny": 3.3345,
        "official": {"amount": 13.2, "discount": 2.5}
      },
      {
        "label": "50 秒",
        "cny": 4.0365,
        "official": {"amount": 16.5, "discount": 2.4}
      },
      {
        "label": "60 秒",
        "cny": 4.7385,
        "official": {"amount": 19.8, "discount": 2.4}
      }
    ]
  }
]

export const MODEL_CATEGORIES = [
  {
    id: 'gpt',
    name: 'GPT',
    iconSvg: OPENAI_ICON,
    kind: 'text',
    groupIds: ['pro-plus', 'gpt-0.18', 'gpt-astra-0.18', 'full', 'gpt-0.35', 'gpt-ultrafast'],
    defaultGroupId: 'gpt-0.18',
  },
  {
    id: 'anthropic',
    name: 'Anthropic',
    iconSvg: CLAUDE_CODE_ICON,
    kind: 'text',
    groupIds: ['anthropic-main', 'anthropic-0.49', 'anthropic-max', 'anthropic-max-external'],
  },
  {
    id: 'grok',
    name: 'Grok',
    iconSvg: X_ICON,
    kind: 'text',
    groupIds: ['grok-4.5'],
  },
  {
    id: 'gemini',
    name: 'Gemini',
    iconSvg: GEMINI_ICON,
    kind: 'text',
    groupIds: ['gemini-antigravity', 'gemini-per-request'],
  },
  {
    id: 'deepseek',
    name: 'DeepSeek',
    iconSrc: '/brand-icons/deepseek.ico',
    kind: 'text',
    groupIds: ['deepseek'],
  },
  {
    id: 'domestic',
    name: 'GLM',
    iconSrc: '/brand-icons/glm.png',
    kind: 'text',
    groupIds: ['domestic'],
  },
  {
    id: 'qwen',
    name: 'Qwen 千问',
    // 官网图标来源：https://qwen.ai/
    iconSrc: '/brand-icons/qwen.png',
    kind: 'text',
    groupIds: ['qwen'],
  },
  {
    id: 'kimi',
    name: 'Kimi',
    iconSrc: '/brand-icons/kimi.ico',
    kind: 'text',
    groupIds: ['kimi'],
  },
  {
    id: 'minimax',
    name: 'MiniMax',
    // 官网图标来源：https://www.minimax.io/favicon.ico
    iconSrc: '/brand-icons/minimax.ico',
    kind: 'text',
    groupIds: ['minimax'],
  },
  {
    id: 'mimo',
    name: '小米 MiMo',
    // 官网图标来源：https://mimo.mi.com/
    iconSrc: '/brand-icons/mimo.png',
    kind: 'text',
    groupIds: ['mimo'],
  },
  {
    id: 'image',
    name: '生图',
    mark: '图',
    kind: 'image',
    groupIds: [],
  },
  {
    id: 'video',
    name: '视频',
    mark: '视',
    kind: 'video',
    groupIds: [],
  },
]

export const TEXT_MODELS = [
  {
    id: 'gpt-6.3-astra',
    name: 'GPT-6.3 Astra',
    description: '适合复杂编程和长程任务。表中为单次输入不超过 27.2 万 tokens 的标准价。',
    // https://developers.openai.com/api/docs/models/gpt-6.3-astra
    officialUsd: { input: 8, output: 40, cachedInput: 0.4 },
  },
  {
    id: 'gpt-6.2-astra',
    name: 'GPT-6.2 Astra',
    description: '适合复杂推理、长程编程和专业文档任务',
    // https://developers.openai.com/api/docs/models/gpt-6.2-astra
    officialUsd: { input: 8, output: 40, cachedInput: 0.4 },
  },
  {
    id: 'gpt-6.2-sol',
    name: 'GPT-6.2 Sol',
    description: '适合日常编程、写作和多步骤任务',
    // https://developers.openai.com/api/docs/models/gpt-6.2-sol
    officialUsd: { input: 2, output: 10, cachedInput: 0.1 },
  },
  {
    id: 'gpt-6.1-sol',
    name: 'GPT-6.1 Sol',
    description: '复杂代码、计算机操作和专业任务',
    officialUsd: { input: 2, output: 10, cachedInput: 0.1 },
  },
  {
    id: 'gpt-6.1-terra',
    name: 'GPT-6.1 Terra',
    description: '视觉推理、精准计算机操作和日常写作',
    // 官方标准价：https://developers.openai.com/api/docs/models/gpt-6.1-terra
    officialUsd: { input: 1, output: 5, cachedInput: 0.05 },
  },
  {
    id: 'gpt-6-sol',
    name: 'GPT-6 Sol',
    description: '复杂代码、智能体工作流和专业任务',
    officialUsd: { input: 2, output: 10, cachedInput: 0.2 },
  },
  {
    id: 'gpt-6-luna',
    name: 'GPT-6 Luna',
    priceNotice: '本站不提供 Luna，后台对接的是 gpt-6.2-sol',
  },
  {
    id: 'gpt-6-astra',
    name: 'GPT-6 Astra',
    description: 'OpenAI 旗舰模型，适合复杂推理、代码、研究和长程任务',
    officialUsd: { input: 10, output: 50, cachedInput: 1 },
    billingOverridesUsd: { cachedInput: 2 },
  },
  {
    id: 'gpt-5.6-sol',
    name: 'GPT-5.6 Sol',
    description: '复杂任务、深度推理和专业代码',
    officialUsd: { input: 5, output: 30, cachedInput: 0.5 },
  },
  {
    id: 'gpt-5.6-terra',
    name: 'GPT-5.6 Terra',
    description: '日常代码、通用任务和稳定对话',
    officialUsd: { input: 2, output: 15, cachedInput: 0.25 },
  },
  {
    id: 'gpt-5.6-luna',
    name: 'GPT-5.6 Luna',
    priceNotice: '本站不提供 Luna，后台对接的是 gpt-6.2-sol',
  },
  {
    id: 'claude-fable-5',
    name: 'Claude Fable 5',
    description: 'Anthropic 写作向模型，适合长文创作、文案润色和自然表达',
    officialUsd: { input: 10, output: 50, cachedInput: 1 },
  },
  {
    id: 'claude-fable-5-2',
    name: 'Claude Fable 5.2',
    description: 'Anthropic 最新满血模型，适合复杂推理、长期任务和高难度代码工作',
    // https://platform.claude.com/docs/en/models/fable-5-2/overview
    officialUsd: { input: 8, output: 40, cachedInput: 0.2 },
  },
  {
    id: 'claude-fable-5-1',
    name: 'Claude Fable 5.1',
    description: 'Anthropic 满血模型，适合长期任务、复杂代码和知识工作',
    officialUsd: { input: 10, output: 50, cachedInput: 0.25 },
  },
  {
    id: 'claude-opus-5-5',
    name: 'Claude Opus 5.5',
    description: 'Anthropic 新一代旗舰模型，适合复杂代码、智能体和专业工作',
    officialUsd: { input: 4, output: 20, cachedInput: 0.2 },
  },
  {
    id: 'claude-haiku-5-5',
    name: 'Claude Haiku 5.5',
    description: 'Anthropic 快速低成本模型，适合分类、信息提取和批量处理',
    officialUsd: { input: 0.1, output: 0.5, cachedInput: 0.01 },
    officialLongContextUsd: { input: 0.5, output: 2.5, cachedInput: 0.05 },
  },
  {
    id: 'claude-haiku-4-5-20251001',
    aliases: ['claude-haiku-4-5'],
    name: 'Claude Haiku 4.5',
    description: 'Anthropic 快速模型，适合日常任务和批量处理',
    officialUsd: { input: 1, output: 5, cachedInput: 0.1 },
  },
  {
    id: 'claude-opus-4-5-20251101',
    aliases: ['claude-opus-4-5'],
    name: 'Claude Opus 4.5',
    description: 'Anthropic 高质量推理模型',
    officialUsd: { input: 5, output: 25, cachedInput: 0.5 },
  },
  {
    id: 'claude-opus-4-6',
    name: 'Claude Opus 4.6',
    description: 'Anthropic 复杂推理和高难度任务模型',
    officialUsd: { input: 5, output: 25, cachedInput: 0.5 },
  },
  {
    id: 'claude-opus-4-7',
    name: 'Claude Opus 4.7',
    description: 'Anthropic 高性能推理模型',
    officialUsd: { input: 5, output: 25, cachedInput: 0.5 },
  },
  {
    id: 'claude-opus-4-8',
    name: 'Claude Opus 4.8',
    description: 'Anthropic 高性能推理模型',
    officialUsd: { input: 5, output: 25, cachedInput: 0.5 },
  },
  {
    id: 'claude-opus-5',
    name: 'Claude Opus 5',
    description: 'Anthropic 满血推理模型，适合重大任务',
    officialUsd: { input: 5, output: 25, cachedInput: 0.5 },
  },
  {
    id: 'claude-sonnet-4-5-20250929',
    aliases: ['claude-sonnet-4-5'],
    name: 'Claude Sonnet 4.5',
    description: '2026-11-30 停止官方 API 服务，新任务使用 Claude Sonnet 5.5',
    officialUsd: { input: 3, output: 15, cachedInput: 0.3 },
  },
  {
    id: 'claude-sonnet-4-6',
    name: 'Claude Sonnet 4.6',
    description: 'Anthropic 均衡型模型，适合代码和日常工作',
    officialUsd: { input: 3, output: 15, cachedInput: 0.3 },
  },
  {
    id: 'claude-sonnet-5-5',
    name: 'Claude Sonnet 5.5',
    description: 'Anthropic 均衡模型，适合代码、智能体任务和日常工作',
    officialUsd: { input: 2, output: 10, cachedInput: 0.1 },
  },
  {
    id: 'claude-sonnet-5',
    name: 'Claude Sonnet 5',
    description: 'Anthropic 新一代均衡模型，适合代码和长任务',
    officialUsd: { input: 2, output: 10, cachedInput: 0.2 },
  },
  {
    id: 'grok-4.7',
    name: 'Grok 4.7',
    description: 'xAI 新一代模型，适合复杂代码、智能体任务和实时搜索',
    officialUsd: { input: 2, output: 6, cachedInput: 0.5 },
  },
  {
    id: 'grok-4.6',
    name: 'Grok 4.6',
    description: 'XAI最新模型，性能直逼OPUS 5跟GPT 5.6 SOL，限制低，速度快，当前非常火热。',
    officialUsd: { input: 2, output: 6, cachedInput: 0.5 },
  },
  {
    id: 'grok-4.5',
    name: 'Grok 4.5',
    description: '速度比 GPT 日常分组更快，风控相对低，支持实时搜索和工具调用',
    officialUsd: { input: 2, output: 6, cachedInput: 0.2 },
  },
  {
    id: 'gemini-4-neon',
    name: 'Gemini 4 Neon',
    description: '适合复杂编程、知识工作和科学任务，支持百万 tokens 上下文；基础、low、medium、high、xhigh 同价',
    // 2026-11-20 核实：https://aistudio.google.com/docs/pricing#gemini-4-neon
    // 标准实时调用价格，输出包含思考 tokens，缓存读取按隐式缓存命中价计算。
    officialUsd: { input: 3, output: 15, cachedInput: 0.15 },
  },
  {
    id: 'gemini-4-hydrogen',
    name: 'Gemini 4 Hydrogen',
    description: '2026-11-12 发布，适合日常编程、快速执行和多步代理任务，支持百万 tokens 上下文',
    // 2026-11-14 核实：https://aistudio.google.com/docs/pricing#gemini-4-hydrogen
    // 标准实时调用价格，缓存读取按隐式缓存命中价计算。
    officialUsd: { input: 1.5, output: 7.5, cachedInput: 0.075 },
  },
  {
    id: 'gemini-4-carbon',
    name: 'Gemini 4 Carbon',
    description: '适合复杂软件开发、数学与科学推理、长程代理任务',
    // 2026-12-01 起的 Google 标准 API 价：https://aistudio.google.com/docs/pricing#gemini-4-carbon
    officialUsd: { input: 4, output: 20, cachedInput: 0.2 },
    priceBasisLabel: 'Google 官方 API 参考价',
    billingOverridesUsd: { input: 2, output: 10, cachedInput: 0.1 },
    billingOverrideLabel: '分组报价基准',
  },
  {
    id: 'gemini-4-argon',
    name: 'Gemini 4 Argon',
    description: '2026-09 发布，适合复杂软件开发、长任务推理和企业知识工作',
    // 2026-12-01 起的 Google 标准 API 价：https://aistudio.google.com/docs/pricing#gemini-4-argon
    officialUsd: { input: 4, output: 20, cachedInput: 0.2 },
    priceBasisLabel: 'Google 官方 API 参考价',
    billingOverridesUsd: { input: 2, output: 10, cachedInput: 0.1 },
    billingOverrideLabel: '分组报价基准',
  },
  {
    id: 'gemini-4-barium',
    name: 'Gemini 4 Barium',
    description: '按渠道公开基准价展示',
    // 2026-10-13 核实：https://yourapi.cn/api/pricing
    // 模型倍率 1、输出倍率 5、缓存倍率 0.05；按每美元 500,000 配额点折算。
    officialUsd: { input: 2, output: 10, cachedInput: 0.1 },
    priceBasisLabel: '渠道基准',
  },
  {
    id: 'gemini-3.8-flash',
    name: 'Gemini 3.8 Flash',
    description: '2026-09 更新，当前主推，适合长程软件开发、自治代理和复杂企业工作流；首发价到 2026-12-31',
    officialUsd: { input: 0.75, output: 3.75, cachedInput: 0.075 },
    featured: true,
    featuredLabel: '主推',
  },
  {
    id: 'gemini-3.7-flash',
    name: 'Gemini 3.7 Flash',
    description: '2026-08 发布，适合代码、代理流程和多模态任务；首发价到 2026-12-31',
    officialUsd: { input: 0.75, output: 3.75, cachedInput: 0.075 },
  },
  {
    id: 'gemini-3.6-flash-tiered',
    name: 'Gemini 3.6 Flash Tiered',
    description: '2026-07 更新，3.6 Flash 分层入口，适合 Antigravity 高频代理任务；首发价到 2026-12-31',
    officialUsd: { input: 0.75, output: 3.75, cachedInput: 0.075 },
  },
  {
    id: 'gemini-3.6-flash',
    name: 'Gemini 3.6 Flash',
    description: '2026-07 更新，适合代码生成、多步代理流程和多模态任务；首发价到 2026-12-31',
    officialUsd: { input: 0.75, output: 3.75, cachedInput: 0.075 },
  },
  {
    id: 'gemini-3.5-flash',
    name: 'Gemini 3.5 Flash',
    description: '2026-05 更新，适合速度优先的代码任务、搜索和工具调用',
    officialUsd: { input: 1.5, output: 9, cachedInput: 0.15 },
  },
  {
    id: 'gemini-3.1-pro-preview',
    name: 'Gemini 3.1 Pro Preview',
    description: '2026-02 更新，适合复杂推理、长上下文和多模态分析',
    officialUsd: { input: 2, output: 12, cachedInput: 0.2 },
  },
  {
    id: 'gemini-3.1-flash-lite',
    name: 'Gemini 3.1 Flash-Lite',
    description: '低延迟低成本模型，适合高频轻量任务、分类和数据提取',
    officialUsd: { input: 0.25, output: 1.5, cachedInput: 0.025 },
  },
  {
    id: 'gemini-3-flash',
    name: 'Gemini 3 Flash',
    description: '3 系列 Flash 入口，适合速度、成本和代理能力平衡',
    officialUsd: { input: 0.5, output: 3, cachedInput: 0.05 },
  },
  {
    id: 'gemini-3-flash-preview',
    name: 'Gemini 3 Flash Preview',
    description: '2025-12 更新，适合多模态理解、代理编程和快速验证',
    officialUsd: { input: 0.5, output: 3, cachedInput: 0.05 },
  },
  {
    id: 'gemini-2.5-pro',
    name: 'Gemini 2.5 Pro',
    description: '2025-06 更新，适合复杂问题推理、代码分析和长任务',
    officialUsd: { input: 1.25, output: 10, cachedInput: 0.125 },
  },
  {
    id: 'gemini-2.5-flash',
    name: 'Gemini 2.5 Flash',
    description: '2025-06 更新，适合大规模处理、低延迟和高吞吐任务',
    officialUsd: { input: 0.3, output: 2.5, cachedInput: 0.03 },
  },
  {
    id: 'gemini-2.5-flash-lite',
    name: 'Gemini 2.5 Flash-Lite',
    description: '2025-07 更新，适合高频分类、简单提取和极低延迟场景',
    officialUsd: { input: 0.1, output: 0.4, cachedInput: 0.01 },
  },
  {
    id: 'deepseek-flash',
    name: 'DeepSeek V4.1 Flash',
    description: '2026-09-10 发布，原生支持多模态，模型名使用 deepseek-flash',
    officialCny: { input: 1, output: 4, cachedInput: 0.02 },
    officialPeakCny: { input: 2, output: 8, cachedInput: 0.04 },
  },
  {
    id: 'deepseek-v4.1-flash-1017',
    name: 'DeepSeek V4.1 Flash 1017',
    description: 'V4.1 Flash 的 1017 版本，按 V4.1 Flash 价格计费',
    officialCny: { input: 1, output: 4, cachedInput: 0.02 },
    officialPeakCny: { input: 2, output: 8, cachedInput: 0.04 },
  },
  {
    id: 'deepseek-v4-flash',
    name: 'DeepSeek V4 Flash 0731',
    description: '旧模型名现由 V4.1 Flash 提供服务，并按 V4.1 Flash 价格计费',
    officialCny: { input: 1, output: 4, cachedInput: 0.02 },
    officialPeakCny: { input: 2, output: 8, cachedInput: 0.04 },
  },
  {
    id: 'deepseek-v4-pro-0813',
    name: 'DeepSeek V4 Pro 0813',
    description: 'V4-Pro-0813 正式版；官方继续提供 API 服务，计费方式保持不变',
    officialCny: { input: 4.5, output: 13.5, cachedInput: 0.15 },
    officialPeakCny: { input: 9, output: 27, cachedInput: 0.3 },
  },
  {
    id: 'glm-5.3-flash',
    name: 'GLM-5.3-Flash',
    description: '国产低成本原生多模态模型，适合代码、代理任务和视觉理解',
    // 2026-10-16 核实：https://docs.bigmodel.cn/cn/guide/start/pricing
    officialCny: { input: 0.8, output: 2.8, cachedInput: 0.23 },
  },
  {
    id: 'glm-5.3',
    name: 'GLM-5.3',
    description: '国产旗舰模型，适合复杂推理、代码和逆向分析场景',
    // 2026-10-16 核实：https://docs.bigmodel.cn/cn/guide/start/pricing
    officialCny: { input: 8, output: 28, cachedInput: 2 },
  },
  {
    id: 'glm-5.2',
    name: 'GLM-5.2',
    description: '国产旗舰模型，适合复杂推理、代码和逆向分析场景',
    officialCny: { input: 8, output: 28, cachedInput: 2 },
  },
  {
    id: 'LongCat-2.0',
    name: 'LongCat-2.0',
    description: '国产长上下文模型，适合代码、代理任务和长流程处理',
    officialCny: { input: 2, output: 8, cachedInput: 0.04 },
  },
  {
    id: 'qwen3.8-max',
    name: 'Qwen3.8 Max',
    description: '原生多模态旗舰模型，适合复杂编程、专业办公和长文档分析',
    // 2026-10-16 核实：https://help.aliyun.com/zh/model-studio/qwen3-8-max
    // 北京地域人民币原价；缓存读取采用普通缓存命中价，不采用显式缓存或批量价格。
    officialCny: { input: 12, output: 36, cachedInput: 1.5 },
  },
  {
    id: 'qwen3.8-flash',
    name: 'Qwen3.8 Flash',
    description: '百万上下文多模态模型，适合高频编程辅助、图文理解和智能体协作',
    // 2026-10-16 核实：https://help.aliyun.com/zh/model-studio/qwen3-8-flash
    // 北京地域人民币原价；缓存读取采用普通缓存命中价。
    officialCny: { input: 0.8, output: 2.7, cachedInput: 0.1 },
  },
  {
    id: 'qwen3.7-max',
    name: 'Qwen3.7 Max',
    description: '复杂编程与专业任务，按当前分组价卡基准计费',
    priceBasisLabel: '分组报价基准',
    officialCny: { input: 12, output: 36, cachedInput: 2.4 },
  },
  {
    id: 'kimi-k3.1-pro',
    name: 'Kimi K3.1 Pro',
    description: '标准版，适合长程编程、复杂任务和深度推理',
    // 2026-12-03 核实 Kimi 官方平台最新模型标准版人民币价：https://platform.kimi.com/
    officialCny: { input: 13, output: 68, cachedInput: 1.3 },
  },
  {
    id: 'kimi-k3',
    name: 'Kimi K3',
    description: '旗舰模型，适合长程编程、知识工作和深度推理',
    officialCny: { input: 20, output: 100, cachedInput: 2 },
  },
  {
    id: 'minimax-m3',
    name: 'MiniMax M3',
    description: '原生多模态模型，适合编程和长程任务；输入、输出、缓存读取均按单次输入是否超过 512K tokens 分档',
    // 2026-10-16 核实：https://platform.minimax.cn/docs/pricing/overview
    // 国内标准服务现行官方价，已含官方永久五折；不采用划线价或优先服务价。
    // 本站请求 ID 与导入脚本保持一致；MiniMax 官方直连接口的 ID 为 MiniMax-M3。
    officialCny: { input: 2.1, output: 8.4, cachedInput: 0.42 },
    officialLongContextCny: { input: 4.2, output: 16.8, cachedInput: 0.84 },
    longContextThresholdLabel: '512K',
  },
  {
    id: 'mimo-v2.6-pro',
    name: 'MiMo-V2.6-Pro',
    description: '全模态旗舰模型，适合复杂编程、长程任务、专业办公和科学研究',
    // 2026-10-16 核实：https://mimo.mi.com/docs/zh-CN/price/pay-as-you-go
    // 国内人民币实时推理价格，不采用批量推理或 UltraSpeed 价格。
    officialCny: { input: 3, output: 6, cachedInput: 0.025 },
  },
  {
    id: 'mimo-v2.6-flash',
    name: 'MiMo-V2.6-Flash',
    description: '低成本全模态模型，适合高频办公、图像音视频理解和规模化任务',
    // 2026-10-16 核实：https://mimo.mi.com/docs/zh-CN/price/pay-as-you-go
    // 国内人民币实时推理价格。
    officialCny: { input: 1, output: 2, cachedInput: 0.02 },
  },
  {
    id: 'hy4-preview',
    name: 'hy4-preview',
    description: '适合长程编程、复杂任务和工具调用',
    officialCny: { input: 6, output: 18, cachedInput: 0.3 },
  },
]

export const IMAGE_GROUP = {
  id: 'image',
  name: '生图分组',
  description: '图片模型按当前分组默认价计费，单位为人民币 / 张',
}

export const IMAGE_MODELS = [
  {
    id: 'gpt-image-2.6-flare',
    name: 'GPT Image 2.6 Flare',
    description: '最新推荐模型，适合快速生成、普通生图和循环 GIF',
    route: '/v1/images/generations',
    spec: '静态图 / GIF',
    groupCnyPerImage: 0.05,
    sizePricesCny: [
      { size: '1K', cnyPerImage: 0.04 },
      { size: '2K', cnyPerImage: 0.05 },
      { size: '4K', cnyPerImage: 0.08 },
    ],
    recommended: true,
  },
  {
    id: 'gpt-image-2.6-sunburst',
    name: 'GPT Image 2.6 Sunburst',
    description: '最新推荐模型，适合高清、精修和循环 GIF',
    route: '/v1/images/generations',
    spec: '静态图 / GIF',
    groupCnyPerImage: 0.05,
    sizePricesCny: [
      { size: '1K', cnyPerImage: 0.04 },
      { size: '2K', cnyPerImage: 0.05 },
      { size: '4K', cnyPerImage: 0.08 },
    ],
    recommended: true,
  },
  {
    id: 'gpt-image-2.5-flare',
    name: 'GPT Image 2.5 Flare',
    description: '上一代模型，适合普通静态生图和批量任务',
    route: '/v1/images/generations',
    spec: '1K / 2K / 4K',
    groupCnyPerImage: 0.05,
    sizePricesCny: [
      { size: '1K', cnyPerImage: 0.04 },
      { size: '2K', cnyPerImage: 0.05 },
      { size: '4K', cnyPerImage: 0.08 },
    ],
  },
  {
    id: 'gpt-image-2.5-sunburst',
    name: 'GPT Image 2.5 Sunburst',
    description: '上一代模型，适合静态图片精修和重要成品',
    route: '/v1/images/generations',
    spec: '1K / 2K / 4K',
    groupCnyPerImage: 0.05,
    sizePricesCny: [
      { size: '1K', cnyPerImage: 0.04 },
      { size: '2K', cnyPerImage: 0.05 },
      { size: '4K', cnyPerImage: 0.08 },
    ],
  },
  {
    id: 'gpt-image-1k-th',
    name: 'GPT Image 1K',
    description: '低成本 1K 图片生成，适合草图和快速测试',
    route: '/v1/images/generations',
    spec: '1K',
    groupCnyPerImage: 0.03,
  },
  {
    id: 'gpt-image-2',
    name: 'GPT Image 2',
    description: '通用生图与改图，适合日常图片任务',
    route: '/v1/images/generations',
    spec: '1K / 2K / 4K',
    groupCnyPerImage: 0.05,
    sizePricesCny: [
      { size: '1K', cnyPerImage: 0.04 },
      { size: '2K', cnyPerImage: 0.05 },
      { size: '4K', cnyPerImage: 0.08 },
    ],
  },
  {
    id: 'grok-imagine-image-2.0',
    name: 'Grok Imagine Image 2.0',
    description: '创意出图、参考图和图片修改，适合多版本尝试',
    route: '/v1/images/generations · /v1/images/edits',
    spec: '文生图 1K / 2K / 4K；修图不传尺寸',
    groupCnyPerImage: 0.10,
  },
  // Nano Banana 价目（2026-12-18，文档 0.1.71）：原生异步入口，香蕉三四档同价。
  {
    id: 'nano-banana-pro',
    name: 'Nano Banana Pro',
    description: '高质量图片生成，适合复杂画面、细节和成品图',
    route: '/v1beta/models/nano-banana-pro:generateContent/async',
    spec: '1K / 2K / 4K',
    groupCnyPerImage: 0.25,
  },
  {
    id: 'nano-banana-2',
    name: 'Nano Banana 2',
    description: '快速图片生成，适合日常出图和成本平衡',
    route: '/v1beta/models/nano-banana-2:generateContent/async',
    spec: '512 / 1K / 2K / 4K',
    groupCnyPerImage: 0.16,
  },
  {
    id: 'nano-banana-2.1',
    name: 'Nano Banana 2.1',
    description: '适合日常生图、参考图和修图',
    route: '/v1beta/models/nano-banana-2.1:generateContent/async',
    spec: '512 / 1K / 2K / 4K',
    groupCnyPerImage: 0.16,
  },
  {
    id: 'nano-banana-3',
    name: 'Nano Banana 3',
    description: '支持 8K 生图、多图参考、透明抠图、蒙版编辑、分层 SVG 和独立放大',
    route: '/v1beta/models/nano-banana-3:generateContent/async',
    spec: '1K / 2K / 4K / 8K',
    priceNote: '四档同价',
    groupCnyPerImage: 0.195,
  },
]

export function calculateTextPrice(officialPrice, multiplier, currency = 'usd', billingOverrides = {}) {
  const exchangeRate = currency === 'cny' ? 1 : EXCHANGE_RATE
  const billingPrice = { ...officialPrice, ...billingOverrides }
  const official = {
    input: officialPrice.input * exchangeRate,
    output: officialPrice.output * exchangeRate,
    cachedInput: officialPrice.cachedInput * exchangeRate,
    total: (officialPrice.input + officialPrice.output) * exchangeRate,
  }

  const group = {
    input: billingPrice.input * multiplier,
    output: billingPrice.output * multiplier,
    cachedInput: billingPrice.cachedInput * multiplier,
    total: (billingPrice.input + billingPrice.output) * multiplier,
  }

  return { official, group }
}

export function getTextModelsForGroup(groupId) {
  const group = TEXT_GROUPS.find((item) => item.id === groupId)
  if (!group) return []
  if (group.perRequestModels) return group.perRequestModels

  const modelMap = new Map(TEXT_MODELS.flatMap((model) =>
    [model.id, ...(model.aliases ?? [])].map((modelId) => [modelId, model]),
  ))
  return group.modelIds
    .map((modelId) => {
      const model = modelMap.get(modelId)
      if (!model) return null

      return {
        ...model,
        id: modelId,
        unavailableMessage: group.unavailableModels?.[modelId] ?? '',
      }
    })
    .filter(Boolean)
}

export function calculateImagePriceCny(cnyPerImage) {
  return cnyPerImage
}

export function getEquivalentDiscount(multiplier, currency = 'usd') {
  const normalizedMultiplier = currency === 'cny' ? multiplier : multiplier / EXCHANGE_RATE
  return `${(normalizedMultiplier * 10).toFixed(1)}折`
}

export function getSavingsPercent(multiplier, currency = 'usd') {
  const normalizedMultiplier = currency === 'cny' ? multiplier : multiplier / EXCHANGE_RATE
  return Math.round((1 - normalizedMultiplier) * 100)
}

// 生图和视频按人民币固定价展示，保留有效小数（如 0.195、2.01195）。
export function formatFixedCny(value) {
  const text = value.toFixed(5).replace(/0+$/, '').replace(/\.$/, '')
  const decimals = text.split('.')[1] ?? ''
  return `¥${decimals.length < 2 ? value.toFixed(2) : text}`
}

export { formatFixedCny as formatVideoCny }

// 示例的官方总价与折数来自主站。本站整单金额沿用同一档的出片价和参考价。
export function videoExampleCny(price, billing) {
  const { outputSeconds, referenceSeconds = 0 } = price.official
  const output = price.cny * (billing === 'item' ? 1 : outputSeconds)
  return formatFixedCny(output + (price.referenceCny ?? 0) * referenceSeconds)
}

export function formatCny(value) {
  if (value > 0 && value < 0.1) {
    return `¥${value.toFixed(4).replace(/0+$/, '').replace(/\.$/, '')}`
  }

  const rounded = Math.round((value + Number.EPSILON) * 100) / 100
  return `¥${rounded.toFixed(2)}`
}
