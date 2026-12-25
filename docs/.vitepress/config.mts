import { defineConfig } from 'vitepress'
import { withSidebar } from 'vitepress-sidebar'

const config = defineConfig({
  lang: 'zh-CN',
  title: 'UseGoodAI.com中转站教程',
  description: '中转站各类教程',
  themeConfig: {
    nav: [
        { text: '快速开始', link: '/quick-start' },
        { text: 'Codex', link: '/codex/' },
        { text: 'Claude', link: '/claude/' },
        { text: 'Antigravity', link: '/clients/antigravity' },
        { text: '国产工具', link: '/domestic/' },
        { text: '其他工具', link: '/clients/' },
        { text: '生图', link: '/images/' },
        { text: '视频', link: '/video' },
        { text: '遇到问题', link: '/errors/' },
        { text: '联系客服', link: '/contact' }
    ],

     search: {
        provider: 'local',
        options: {
          miniSearch: {
            options: {
              // 默认分词只按空格和标点切开，中文整句会变成一个词；改按中文词语切分。
              tokenize: (text) => {
                if (typeof Intl === 'undefined' || !Intl.Segmenter) return text.split(/[\s\p{P}]+/u).filter(Boolean)
                const segmenter = new Intl.Segmenter('zh-CN', { granularity: 'word' })
                return Array.from(segmenter.segment(text)).filter((part) => part.isWordLike).map((part) => part.segment)
              }
            }
          }
        }
    }
}

})

const siteConfig = withSidebar(config, {
  documentRootPath: 'docs',
  useTitleFromFileHeading: true,
  useTitleFromFrontmatter: true,
  frontmatterTitleFieldName: 'sidebarTitle',
  useFolderTitleFromIndexFile: true,
  useFolderLinkFromIndexFile: true,
  collapsed: true,
  includeRootIndexFile: false,
  includeFolderIndexFile: false,
  excludeByGlobPattern: ['buy.md', 'models.md', 'radar.md'],
  manualSortFileNameByPriority: [
    'quick-start.md',
    'codex-cc-switch.md',
    'image-video-group-image.md',
    'codex-models.md',
    'codex-chinese.md',
    'models.md',
    'codex',
    'manual-config.md',
    'chatgpt-login.md',
    'commands.md',
    'advanced.md',
    'skills.md',
    'superpowers.md',
    'tools.md',
    'git.md',
    'log-sqlite.md',
    'claude',
    'claude-code.md',
    'desktop.md',
    'domestic',
    'kimi-code.md',
    'deepseek-harness.md',
    'qwen-code.md',
    'workbuddy.md',
    'trae.md',
    'cherry-studio.md',
    'clients',
    'antigravity.md',
    'vscode.md',
    'jetbrains.md',
    'gemini-cli.md',
    'open-webui.md',
    'librechat.md',
    'openclaw.md',
    'hermes.md',
    'images',
    'infinite-canvas.md',
    'image-generation.md',
    'codex-image.md',
    'params.md',
    'external',
    'base-url.md',
    'compatibility.md',
    'user-agent.md',
    'index.md',
    'errors',
    'contact.md'
  ]
})

// Keep the existing tutorial URL, but give Antigravity its own visible
// sidebar entry rather than nesting it inside the collapsed client group.
const sidebar = siteConfig.themeConfig?.sidebar
if (Array.isArray(sidebar)) {
  const clients = sidebar.find(item => item.items?.some(child => child.link === '/clients/antigravity'))
  const entryIndex = clients?.items?.findIndex(item => item.link === '/clients/antigravity') ?? -1
  const codexIndex = sidebar.findIndex(item => item.text === 'Codex')
  if (clients?.items && entryIndex >= 0 && codexIndex >= 0) {
    const [antigravity] = clients.items.splice(entryIndex, 1)
    sidebar.splice(codexIndex, 0, antigravity)
  }

  // 视频生成入口紧跟在 Antigravity 接入后面，位于左侧栏第 7 位。
  const videoIndex = sidebar.findIndex(item => item.link === '/video')
  if (videoIndex >= 0) {
    const [video] = sidebar.splice(videoIndex, 1)
    const antigravityIndex = sidebar.findIndex(item => item.link === '/clients/antigravity')
    sidebar.splice(antigravityIndex >= 0 ? antigravityIndex + 1 : videoIndex, 0, video)
  }
}

export default siteConfig
