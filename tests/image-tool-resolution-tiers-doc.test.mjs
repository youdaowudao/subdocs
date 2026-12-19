import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

const params = readFileSync(new URL('../docs/images/params.md', import.meta.url), 'utf8')
const imageTool = readFileSync(new URL('../docs/image-video-group-image.md', import.meta.url), 'utf8')

test('keeps defaults and known combinations distinct from request limits and delivery promises', () => {
  assert.match(params, /`gpt-image-1k-th`[^\n]*`size`/)
  assert.match(params, /默认.{0,8}`1024x1024`.{0,12}`high`/)
  assert.match(params, /1K、2K、4K 表示.{0,8}长边.{0,5}档位/)
  assert.match(params, /4K 可以由生成结果缩放得到，不代表原生 4K/)
  assert.match(params, /单次.{0,10}1 至 10 笔/)
  assert.match(params, /8K.{0,35}上游/)
  assert.match(imageTool, /`nano-banana-pro` \| .*复杂画面/)
  assert.doesNotMatch(imageTool + params, /只出 1K 方图|只能 `1024x1024`|1 至 9 张|不支持 `xhigh`|实测交付文件|当前只输出|保证.{0,5}交付 8K/)
  assert.doesNotMatch(params, /首次结果|重试结果|本轮结果|HTTP 502/)
})
