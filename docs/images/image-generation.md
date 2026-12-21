# 生图 API

本文适合自己写程序生图或改图的人。Nano Banana 用 **Gemini 原生异步接口**，其中 Nano Banana 3 可请求 8K 生图、参考图编辑和透明抠图；GPT Image、Grok 和 Muse Image 用 Images 接口。两种接口都使用**专门画图分组**的 Key。直接让 Codex 生图，见 [安装生图工具](/image-video-group-image)。

<!-- 2026-12-20 文档版本 0.1.76，增加 Muse Image 2.0 调用。 -->

## 用 Nano Banana 生成或修改图片

Nano Banana 2、2.1、3 和 Pro 都从原生入口提交。第一次调用用 `nano-banana-3`，按下面三步取回图片：

1. 按 [8K 文生图示例](/images/params#nano-banana-async) 发出一笔请求。修改已有图片时，用同一入口加参考图。
2. 收到 `202` 后记下 `task_id`，用原 Key [查询同一任务](/images/params#nano-banana-result)。`202` 只表示已受理，不是出图完成。
3. 任务完成后下载所有有效原件，不给下载链接附带 Key。断线或取件失败，用原任务号继续，不重新生成。

做透明抠图、蒙版编辑、分层 SVG 或放大已有图片时，按 [参考图和专项操作](/images/params#nano-banana-editing) 填参数。

需要 SVG 指定 ID、源码精确编辑或独立 PNG 图层等高级能力时，可按[图片能力声明](/images/params#nano-banana-capabilities) 添加同一个可选请求头。

## 用 Muse Image 2.0 生成或修改图片

向 `POST https://api.usegoodai.com/v1/images/generations/async` 提交 JSON，请求头使用 `Authorization: Bearer <API_KEY>` 和 `Content-Type: application/json`。

```json
{
  "model": "muse-image-2.0",
  "prompt": "清晨的海边书店",
  "size": "16:9",
  "n": 1
}
```

由模型自动决定尺寸时省略 `size` 或填 `auto`。修改图片使用 `POST /v1/images/edits/async` 和 `multipart/form-data`，一张参考图用 `image`，多张使用 `image[]`。HTTP 202 返回 `task_id` 后，按[图片任务查询方式](/images/params#nano-banana-result)继续等待并下载实际格式的原件。

## 用 GPT Image 或 Grok 的 Images 接口

下面用 `gpt-image-2.6-flare` 示范。换用 Grok 时，按 [生图参数汇总](/images/params) 选择模型和字段。GPT Image 2.6 的循环动图看 [GIF 请求体](/images/params#gif)。

### 懒人方法：让 AI 写一个测试脚本

把下面这段发给能操作本机文件的 AI：

```text
请帮我写一个测试 UseGoodAI 生图接口的可运行脚本。

要求：
1. 只写一个脚本文件，文件名用中文，例如 `生成图片.py`、`生成图片.ps1` 或 `生成图片.sh`。
2. 不安装依赖；本机确实缺少工具时先告诉我缺什么，等我确认。
3. 调用接口：POST https://api.usegoodai.com/v1/images/generations，请求头 Authorization: Bearer <API_KEY>，API Key 留一个配置项让我自己填。
4. 请求体参考 gpt-image-2.6-flare 的 1K 方图调用方法，例如：
   {"model":"gpt-image-2.6-flare","prompt":"生成一张白底玻璃杯产品图","size":"1024x1024"}
5. 原始返回保存为 response.json；有 data[].b64_json 时先解码，没有时下载 data[].url；都没有有效图片时保留 response.json 并显示接口返回的错误信息。
6. 图片保存为 outputs/image.png。
```

### 生成一张图

把专门画图分组的 Key 放进环境变量：

::: code-group

```bash [Mac / Linux]
export USEGOODAI_API_KEY="你的 API Key"
```

```powershell [Windows PowerShell]
$env:USEGOODAI_API_KEY="你的 API Key"
```

:::

发送请求，原始返回保存为 `response.json`：

```bash
curl https://api.usegoodai.com/v1/images/generations \
  -H "Authorization: Bearer $USEGOODAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "gpt-image-2.6-flare",
    "prompt": "为一家现代咖啡店生成一张温暖明亮的产品宣传图，画面包含一杯拿铁、一块可颂和简洁的中文标题区域。",
    "size": "1024x1024"
  }' \
  -o response.json
```

图片在返回的 `data[].b64_json` 或 `data[].url` 里。下面用 Python 标准库把图片保存为 `outputs/image.png`：

```python
import base64
import json
import os
import urllib.request

with open("response.json", "r", encoding="utf-8") as file:
    response = json.load(file)

def read_image_bytes(item):
    image_base64 = item.get("b64_json")
    image_url = item.get("url")

    if isinstance(image_base64, str) and image_base64.strip():
        try:
            return base64.b64decode(image_base64)
        except Exception:
            if not isinstance(image_url, str) or not image_url.strip():
                raise

    if isinstance(image_url, str) and image_url.strip():
        with urllib.request.urlopen(image_url, timeout=60) as remote:
            return remote.read()

    return None

image_bytes = None
for item in response.get("data", []):
    if isinstance(item, dict):
        image_bytes = read_image_bytes(item)
        if image_bytes:
            break

if not image_bytes:
    raise RuntimeError("response.json 里没有有效的 data[].b64_json 或 data[].url")

os.makedirs("outputs", exist_ok=True)
with open("outputs/image.png", "wb") as file:
    file.write(image_bytes)
```

### 修改图片

修改图片和参考图生成使用 `POST /v1/images/edits`，以表单上传原图：

```bash
curl https://api.usegoodai.com/v1/images/edits \
  -H "Authorization: Bearer $USEGOODAI_API_KEY" \
  -F "model=gpt-image-2.6-flare" \
  -F "image=@input.png" \
  -F "prompt=保持主体不变，把背景改成明亮的办公室场景。" \
  -o response.json
```

返回格式和生成接口相同，用上面的 Python 代码保存。

### Images 请求失败时怎么查

| 遇到的问题 | 处理方法 |
| --- | --- |
| 返回 `401` | 检查环境变量里的 Key 是否完整，重新复制后再试 |
| 返回 `403` 或模型不可用 | 换成 **专门画图分组** 的 Key |
| 返回参数错误 | 删掉可选参数，只保留 `model`、`prompt`、`size` 再试；尺寸规则看 [生图参数汇总](/images/params) |
| 返回 `429` 或 `5xx` | 暂停提交，查看错误原因及原请求的用量记录；是否受理不明时，不要直接重发 |
| 保存的图片打不开 | 先对 `b64_json` 做 Base64 解码再写文件，不要把原文直接写进图片 |
| 网页前端直接请求报 CORS 错误 | 不要在浏览器前端直接调用，Key 会泄露；由后端请求 UseGoodAI，再把图片返回给前端 |
