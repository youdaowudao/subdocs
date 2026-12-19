import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const imageToolDocSource = readFileSync(
  new URL('../docs/image-video-group-image.md', import.meta.url),
  'utf8',
)
const paramsSource = readFileSync(new URL('../docs/images/params.md', import.meta.url), 'utf8')
const apiSource = readFileSync(new URL('../docs/images/image-generation.md', import.meta.url), 'utf8')
const quickStartSource = readFileSync(new URL('../docs/quick-start.md', import.meta.url), 'utf8')
const configSource = readFileSync(new URL('../docs/.vitepress/config.mts', import.meta.url), 'utf8')
const customCssSource = readFileSync(new URL('../docs/.vitepress/theme/custom.css', import.meta.url), 'utf8')
const ccSwitchSource = readFileSync(new URL('../docs/codex-cc-switch.md', import.meta.url), 'utf8')

test('starts with the assistant and keeps terminal installation in a folded section', () => {
  const assistant = imageToolDocSource.indexOf('## 1. 安装生图工具')
  const terminal = imageToolDocSource.indexOf('<summary>准备画图密钥并用终端安装</summary>')
  const testImage = imageToolDocSource.indexOf('## 2. 打开 Codex 开始生图')

  assert.ok(assistant > 0)
  assert.ok(terminal > assistant)
  assert.ok(testImage > terminal)
  assert.match(imageToolDocSource.slice(assistant, terminal), /勾选 \*\*生图工具\*\*，点 \*\*接入\*\*/)
  assert.match(imageToolDocSource, /<a id="_1-创建专门画图分组的-api-key"><\/a>/)
  assert.match(imageToolDocSource, /专门画图分组/)
  assert.match(imageToolDocSource, /\/images\/画图\/画图专用分组\.jpg/)
  assert.match(imageToolDocSource, /irm https:\/\/docs\.usegoodai\.com\/install\/usegoodai-imagines-tool\/install\.ps1 \| iex/)
  assert.match(imageToolDocSource, /curl -fsSL https:\/\/docs\.usegoodai\.com\/install\/usegoodai-imagines-tool\/install\.sh \| bash/)
  assert.match(imageToolDocSource, /完全退出 Codex 再重新打开（放行规则在启动时加载），新建任务/)
  assert.match(imageToolDocSource, /图片会直接显示在对话中/)
})

test('keeps secondary information collapsed and retains the DIY Python path at the end', () => {
  const diySection = imageToolDocSource.indexOf('不用一键安装：让 Codex 创建 Python 脚本')
  const troubleshootingSection = imageToolDocSource.indexOf('## 安装或生图失败')
  const customerPath = imageToolDocSource.slice(0, diySection)

  assert.match(imageToolDocSource, /查看常用说法/)
  assert.match(imageToolDocSource, /查看支持的模型/)
  assert.match(imageToolDocSource, /更新、卸载和文件位置/)
  assert.ok(troubleshootingSection > 0)
  assert.ok(diySection > troubleshootingSection)
  assert.match(imageToolDocSource, /在当前文件夹创建一个可运行的单文件生图脚本/)
  assert.match(imageToolDocSource, /#### 自建脚本规则/)
  assert.match(imageToolDocSource, /创建或更新当前项目根目录的 AGENTS\.md/)
  assert.match(imageToolDocSource, /https:\/\/docs\.usegoodai\.com\/images\/params\.html/)
  assert.doesNotMatch(customerPath, /POST https:\/\/api\.usegoodai\.com/)
})

test('leads with Nano Banana native async and documents submission, editing and recovery', () => {
  assert.match(paramsSource, /## Nano Banana 的 Gemini 原生异步[\s\S]*\n## GPT Image 2\.6/)
  assert.match(apiSource, /## 用 Nano Banana 生成或修改图片[\s\S]*\n## 用 GPT Image/)
  assert.doesNotMatch(imageToolDocSource + apiSource + paramsSource, /\/v1\/responses|旧版 Responses/)
  for (const value of [
    'POST https://api.usegoodai.com/v1beta/models/{模型名}:generateContent/async',
    'Authorization: Bearer <API_KEY>',
    '"imageSize": "8K", "aspectRatio": "16:9"',
    'TRANSPARENT', 'inlineData', 'SVG_LAYERING', 'UPSCALE', 'imageMetadata.referenceType', 'BASE_IMAGE', 'MASK',
    'HTTP `202`', 'task_id', 'Retry-After', 'result.data[].url', 'result_expires_at', 'http_status', 'error.message',
  ]) assert.ok(paramsSource.includes(value), `missing native API contract: ${value}`)
  for (const anchor of ['nano-banana-async', 'nano-banana-result', 'nano-banana-editing']) {
    assert.ok(apiSource.includes(`/images/params#${anchor}`), `missing API link: ${anchor}`)
    assert.ok(paramsSource.includes(`{#${anchor}}`), `missing params anchor: ${anchor}`)
  }
})

test('teaches batch delivery, original prompts and recovery before suggesting any new purchase', () => {
  const guide = imageToolDocSource.split('## 2. 打开 Codex 开始生图')[1].split('<summary>不用一键安装')[0]
  for (const phrase of ['V0.12.0', '最多 10 笔', '逐张保存', '额外图片', '按原任务号找回', '找回', '原任务号', '仍在处理', '未发出', '状态未确认', '不会自动补单', 'UTF-8', '不改写', '移出', '备份']) {
    assert.ok(guide.includes(phrase), phrase)
  }
  assert.match(guide, /透明底.{0,15}贴纸/)
  assert.match(guide, /新版 GPT Image、Grok 和 Nano Banana 都能在原件有效期内继续取图/)
  for (const value of ['Gemini 原生异步', '画 8K 横图', '按蒙版修改', '生成分层 SVG', '放大已有图片', '三张参考图']) {
    assert.ok(guide.includes(value), `missing Codex example: ${value}`)
  }
  assert.match(guide, /同系列.{0,30}原型号/)
  assert.doesNotMatch(guide, /稍后重新发一次|重新生成一次|权限.{0,15}再试|会报告文件的实际动画信息|工具支持 1K 档|只输出 1024x1024/)
  assert.doesNotMatch(imageToolDocSource + paramsSource, /--request-format|user_declared/)
})

test('distinguishes documented API examples from the image tool and its upload limits', () => {
  for (const phrase of ['有效期内的原件', '原任务号', '每笔', '最多 3 笔', '16 张', '50 MiB', '200 MiB', '100 MiB', '只传本机路径', '只从相应的结果字段取件']) {
    assert.ok(paramsSource.includes(phrase), phrase)
  }
  assert.match(paramsSource, /`nano-banana-3`[\s\S]*`8K`[\s\S]*`4:3`/)
  assert.match(paramsSource, /GPT Image 和 Grok 默认异步提交/)
  assert.doesNotMatch(paramsSource, /工具暂不提供这些选项|工具支持一张或两张输入图/)
})

test('keeps the five primary sidebar paths in the requested order and visually numbered', () => {
  assert.match(
    configSource,
    /'quick-start\.md',\s*'codex-cc-switch\.md',\s*'image-video-group-image\.md',\s*'codex-models\.md',\s*'codex-chinese\.md',[\s\S]*?'clients'/,
  )
  assert.match(configSource, /frontmatterTitleFieldName:\s*'sidebarTitle'/)
  assert.match(ccSwitchSource, /^sidebarTitle:\s*CC Switch 接入$/m)
  assert.match(customCssSource, /\.link\[href='\/quick-start\.html'\]::before\s*\{[\s\S]*?content:\s*'1\.'/)
  assert.match(customCssSource, /\.link\[href='\/codex-cc-switch\.html'\]::before\s*\{[\s\S]*?content:\s*'2\.'/)
  assert.match(customCssSource, /\.link\[href='\/image-video-group-image\.html'\]::before\s*\{[\s\S]*?content:\s*'3\.'/)
  assert.match(customCssSource, /\.link\[href='\/codex-models\.html'\]::before\s*\{[\s\S]*?content:\s*'4\.'/)
  assert.match(customCssSource, /\.link\[href='\/codex-chinese\.html'\]::before\s*\{[\s\S]*?content:\s*'5\.'/)
  assert.match(customCssSource, /\.VPSidebar \.link\[href='\/codex-cc-switch\.html'\] \.text/)
  assert.match(customCssSource, /white-space:\s*nowrap/)
  assert.match(quickStartSource, /\[安装生图工具\]\(\/image-video-group-image\)/)
})


test('teaches the inherited Banana 2.1 and voice/format selection without a second install', () => {
  const speech = readFileSync(new URL('../docs/video.md', import.meta.url), 'utf8').split('<details id="speech">')[1].split('</details>')[0]
  assert.match(imageToolDocSource, /`nano-banana-2.1`/)
  assert.match(imageToolDocSource, /V0.10.11/)
  for (const value of ['alloy','aria','coral','nova','shimmer','sage','echo','helio','onyx','fable','bud','mp3','wav','opus','pcm']) {
    assert.ok(speech.includes('`' + value + '`'), value)
  }
  assert.match(speech, /不返回音色列表/)
  assert.match(speech, /其他音色名称或 ID/)
})


test('keeps canvas source-video editing on the canvas node and audio choices in current settings', () => {
  const canvas = readFileSync(new URL('../docs/images/infinite-canvas.md', import.meta.url), 'utf8')
  for (const phrase of ['新建画布','把源视频拖入画布','「视频」节点','全能参考模式','「参考内容」','只接一段源视频','支持源视频编辑的型号','自定义音色','MP3、WAV、Opus、PCM']) assert.ok(canvas.includes(phrase), phrase)
  assert.match(canvas, /\]\(\/video#model-specs\)/)
  assert.match(canvas, /\]\(\/video#speech\)/)
  assert.doesNotMatch(canvas, /gemini-omni-1\.2-flash-v2v|omni-fast-v2v/)
  assert.match(canvas, /声音选 `Alloy`，格式选 `MP3`/)
})
