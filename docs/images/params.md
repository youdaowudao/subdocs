# 生图参数汇总

<!-- 2026-12-20 文档版本 0.1.76，补充 Muse Image 2.0 参数。 -->

自己写脚本时，用本页核对请求体中的模型、尺寸、参考图和返回字段。直接在 Codex 里画图，见 [安装生图工具](/image-video-group-image)。API Key 使用 **专门画图分组** 的 Key，价格看 [模型价格](/models)。

## 接口和鉴权

根地址 `https://api.usegoodai.com`。提交和查询都用 `Authorization: Bearer <API_KEY>`。调用 Nano Banana 原生异步时，选用已开通该接口的画图分组 Key。

<div style="overflow-x: auto" tabindex="0" role="region" aria-label="生图接口，可左右滚动">

| 模型 | 文生图 | 参考图和修图 | 尺寸参数 |
| --- | --- | --- | --- |
| `nano-banana-2`、`nano-banana-2.1`、`nano-banana-3`、`nano-banana-pro` | [Gemini 原生异步](#nano-banana-async) | 同一接口，在 `parts` 内加参考图 | `generationConfig.imageConfig` 中的 `imageSize`、`aspectRatio` |
| `gpt-image-2.6-flare` | `POST /v1/images/generations` | `POST /v1/images/edits` | `size` |
| `gpt-image-2.6-sunburst` | `POST /v1/images/generations` | `POST /v1/images/edits` | `size` |
| `gpt-image-2.5-flare` | `POST /v1/images/generations` | `POST /v1/images/edits` | `size` |
| `gpt-image-2.5-sunburst` | `POST /v1/images/generations` | `POST /v1/images/edits` | `size` |
| `gpt-image-2` | `POST /v1/images/generations` | `POST /v1/images/edits` | `size` |
| `gpt-image-1k-th` | `POST /v1/images/generations` | `POST /v1/images/edits` | `size` |
| `grok-imagine-image-2.0` | `POST /v1/images/generations` | `POST /v1/images/edits` | `size` + `aspect_ratio` |
| `muse-image-2.0` | `POST /v1/images/generations/async` | `POST /v1/images/edits/async` | `size`，如 `auto`、`16:9`、`1280x720` |

</div>

Nano Banana 把参考图放进 JSON 的 `inlineData`。GPT Image、Grok 和 Muse Image 的 Images 编辑入口用 `multipart/form-data` 上传，一张图用字段 `image`，多张图用 `image[]`。

### 一键工具怎样提交和找回图片

V0.12.0 的 GPT Image 和 Grok 默认异步提交，Nano Banana 使用 Gemini 原生异步，V0.13.0 新增 Muse Image 2.0 的 Images 异步。中断后，把原调用编号或任务号交给 Codex，取回有效期内的原件。

每笔只请求一张。工具单次可提交 1 至 10 笔，同时最多 3 笔。参考图张数单独计算。下面是工具在本机执行的限制。

| 对象 | 限制 |
| --- | --- |
| GPT Image、Grok、Muse Image 参考图 | 最多 16 张，每张不超过 50 MiB，合计不超过 200 MiB |
| Gemini 图片参考图 | 按实际素材提交，能否受理以主站和上游为准 |
| 响应大小 | 异步单件原件 200 MiB，提交、查询和旧同步响应 100 MiB。取件超限时保留已知任务号 |

在 Codex 中只传本机路径，图片由工具上传。下文的档位和比例是请求示例。用 Grok 或 Nano Banana 指定数字比例时，两边都填正整数。能否使用、能否一次接收所有参考图，由上游决定。

## Nano Banana 的 Gemini 原生异步 {#nano-banana-async}

文生图、参考图和修图共用 `POST https://api.usegoodai.com/v1beta/models/{模型名}:generateContent/async`。模型名填在 URL：`nano-banana-2`、`nano-banana-2.1`、`nano-banana-3` 或 `nano-banana-pro`。请求头加 `Content-Type: application/json`。

### 提交一张 8K 横图

把画图分组的 Key 存入本机环境变量 `USEGOODAI_API_KEY`，并把下面的 JSON 保存为 `request.json`。Nano Banana 3 的 `8K`、`16:9` 实测返回过 10880 × 6120 原件；实际像素以上游返回为准。

```json
{
  "contents": [{
    "role": "user",
    "parts": [{"text": "生成一张白底玻璃杯产品图"}]
  }],
  "generationConfig": {
    "responseModalities": ["IMAGE"],
    "imageConfig": {"imageSize": "8K", "aspectRatio": "16:9"}
  }
}
```

```bash
curl -sS -D receipt-headers.txt \
  'https://api.usegoodai.com/v1beta/models/nano-banana-3:generateContent/async' \
  -H "Authorization: Bearer $USEGOODAI_API_KEY" \
  -H 'Content-Type: application/json' \
  --data-binary @request.json -o receipt.json
```

### 请求参数

<div style="overflow-x: auto" tabindex="0" role="region" aria-label="Nano Banana 原生异步参数，可左右滚动">

| 字段 | 写法 |
| --- | --- |
| `contents[0].parts[].text` | 画面描述或修改指令。上传参考图时，把文字放在图像项之后 |
| `contents[0].parts[].inlineData` | 每张参考图放一项。`mimeType` 填素材实际类型，例如 `image/png` 或 `image/jpeg`，`data` 填纯 Base64 字符串 |
| `generationConfig.responseModalities` | 必须包含 `IMAGE`。普通生图和修图填 `["IMAGE"]`，SVG 和蒙版示例填 `["TEXT", "IMAGE"]` |
| `imageConfig.imageSize` | Nano Banana 3 可请求 `1K`、`2K`、`4K`、`8K`。其他型号按上游可用档位填写。工具的常规默认是 `1K` |
| `imageConfig.aspectRatio` | 用 `16:9`、`9:16`、`4:3`、`1:1` 等比例，宽高各填一个正整数。工具的常规默认是 `1:1` |
| `imageConfig.background` | 要求透明底时填 `TRANSPARENT`。透明抠图已实测输出 PNG |
| `imageConfig.imageOutputOptions.mimeType` | 可选的输出类型请求，例如 `image/png`。只在有指定需求时传，保存时按实际返回的类型取扩展名 |
| `imageConfig.task` | 专项操作使用 `SVG_LAYERING` 或 `UPSCALE`。普通生成、参考图和透明抠图省略 |

</div>

表中的 `imageConfig` 都在 `generationConfig` 内。一次提交创建一个任务，多张图可分别提交并保存各自的任务号。`size`、`quality` 和 `n` 属于其他入口的写法。

### 可选的图片能力声明 {#nano-banana-capabilities}

高级图片任务可以在原生 Gemini 请求中附加 `X-Image-Capabilities`，主站根据实际账号配置选择合适的上游。普通请求直接沿用上面的调用方式。请求头可省略，可用逗号声明多项能力，也可重复传递同一个头。例如，生成 SVG 时同时指定图形元素 ID 和嵌入图片 ID，可以在原有提交命令中加上：

```bash
-H 'X-Image-Capabilities: svg_text_id,svg_embedded_image_id'
```

可声明的标识如下。自动识别项也允许按需显式声明。新增合法的自定义标识使用同一请求头。

| 功能 | 能力标识 | 怎样表达 |
| --- | --- | --- |
| 普通 4K、8K 输出 | `output_4k`、`output_8k` | `imageSize` 自动识别 |
| 多参考图 | `multi_reference` | 多张图片输入自动识别 |
| 透明文生图、透明改图 | `transparent_generate`、`transparent_edit` | `background` 与图片输入自动识别 |
| 透明抠图、透明 PNG 改色 | `transparent_cutout`、`transparent_recolor` | 按需声明 |
| 独立放大、8K 独立放大 | `upscale`、`upscale_8k` | `task=UPSCALE` 与输出档位自动识别 |
| 原生蒙版、8K 输出蒙版编辑 | `mask_edit`、`mask_8k` | MASK 参考角色与输出档位自动识别 |
| 文字形式 SVG、位图转 SVG | `svg_from_text`、`svg_from_image` | `task=SVG_LAYERING` 与输入类型自动识别 |
| 文字 SVG 指定元素、分组 ID | `svg_text_id` | 声明 |
| SVG 指定嵌入图片 ID | `svg_embedded_image_id` | 声明 |
| 位图转 SVG 并指定 ID | `svg_image_id` | 声明 |
| SVG 源码精确编辑 | `svg_xml_edit` | 声明 |
| 8K 大原图透明抠图 | `transparent_8k_input` | 声明确切输入图规格 |
| 一次返回多张独立 PNG 图层 | `png_layers` | 声明 |

能力声明仅用于主站选号。原有协议字段和具体提示词照常填写。8K 原图抠图的输入规格与输出 `imageSize` 分别设置；源码精确编辑中保留已有 ID 只需表达 `svg_xml_edit`。实际生成结果以任务返回的有效原件为准。

### 参考图、透明抠图和专项操作 {#nano-banana-editing}

- **参考图编辑**：在 `parts` 中把待修改的原图放第一项，其他参考图按用途依次添加，最后放修改指令。连续修改时，把上一次选定的成品作为新的原图。
- **透明抠图**：传入一张原图，在 `imageConfig` 填 `{"imageSize":"1K","aspectRatio":"1:1","background":"TRANSPARENT"}`。在修改指令中说明要保留的主体。此实测写法省略输出类型。
- [生成分层 SVG 并指定元素 ID](#nano-banana-svg-ids)
- **独立放大**：`parts` 只传一张原图，`responseModalities` 填 `["IMAGE"]`，`imageConfig` 填 `{"task":"UPSCALE","imageSize":"8K"}`，省略提示词和比例。
- **蒙版编辑**：按一张底图、一张二值蒙版、文字的顺序传。在两张图各自的 `part` 中，把 `imageMetadata.referenceType` 分别填为 `BASE_IMAGE`、`MASK`，与该项的 `inlineData` 并列。`responseModalities` 填 `["TEXT", "IMAGE"]`，未指定规格时 `imageConfig` 可留 `{}`。修改意图写在 `text` 项。

### 生成分层 SVG 并指定元素 ID {#nano-banana-svg-ids}

用 `nano-banana-3` 生成分层 SVG 时，在提示词里写清每个对象的 SVG 元素和所需的 `id`。图层组 `<g>`、矢量图形、可编辑文字 `<text>` 和嵌入图片 `<image>` 都有实测样例。画面上有两个相同对象时，用位置区分。需要固定分组时，写清子元素属于哪个组，并为每个元素指定唯一 ID。

将下面的 JSON 保存为 `request.json`，沿用上面的提交命令。`imageConfig.task` 选 `SVG_LAYERING`，ID 要求写在 `contents[0].parts[0].text`。

```json
{
  "contents": [{
    "role": "user",
    "parts": [{
      "text": "生成一个可编辑的分层 SVG。左右各一个标志，两个标志各有一个看起来相同的红色圆形，底部有一行真正的可编辑文字 READY。左边的组 <g> 的 id 是 grp-a17m，其圆形 <circle> 的 id 是 dot-a18m。右边的组 <g> 的 id 是 grp-b27n，其圆形 <circle> 的 id 是 dot-b28n。底部的 <text> 元素 id 是 caption-c31p。每个 id 原样写入对应 XML 元素的 id 属性，只出现一次，画面上只显示文字 READY。"
    }]
  }],
  "generationConfig": {
    "responseModalities": ["TEXT", "IMAGE"],
    "imageConfig": {"task": "SVG_LAYERING"}
  }
}
```

按原任务号查询，完成后下载 `image/svg+xml` 原件。用文本编辑器打开 `.svg`，搜索 `id="dot-a18m"`，核对它只出现一次、写在 `<circle>` 上，并且在 `id="grp-a17m"` 的组内。其余 ID 按同样的方法检查。任务附带的 PNG 可用于预览画面。 [按任务号查询和下载](#nano-banana-result)

### 按任务号查询和下载 {#nano-banana-result}

收到 HTTP `202` 后，保存 `receipt.json` 的 `task_id`。用原 Key 请求 `GET https://api.usegoodai.com/v1/images/tasks/{task_id}`。`processing` 按 `Retry-After` 等待，通常为 3 秒。

```bash
curl -sS -D task-headers.txt 'https://api.usegoodai.com/v1/images/tasks/<task_id>' \
  -H "Authorization: Bearer $USEGOODAI_API_KEY" -o task.json
```

| `task.json` 的 `status` | 处理方式 |
| --- | --- |
| `completed` | 下载 `result.data[].url`。下载请求省略 API Key。有 `result_expires_at` 时，按该字段的 Unix 秒时间戳在过期前取件 |
| `failed` | 读取任务的 `http_status` 和 `error.message`。查询本身仍可能返回 HTTP `200` |
| `unknown` | 保留原任务号，结果待确认。遇到查询中断也沿用原号 |

提交被明确拒绝时，显示 HTTP 状态码和 `error.message`。连接中断或收到 HTTP `202` 却缺少有效任务号时，将本笔标为受理待确认，避免自动重发。原件下载失败时，仍用原任务号查结果。

## GPT Image 2.6 {#gpt-image-2-6}

`gpt-image-2.6-flare` 适合普通生图和批量任务，`gpt-image-2.6-sunburst` 适合高清、精修和重要成品。两个模型参数相同，都支持文生图、参考图、修图和多图，使用 `size`、`quality` 和 `output_format`，不使用 `resolution` 或 `aspect_ratio`。

下表列出静态图的常用写法。GIF 使用后面的动画参数。

| 参数 | 写法 |
| --- | --- |
| `prompt` | 必填，完整图片描述或修改指令 |
| `size` | `auto` 或 `宽x高`，宽高各填一个正整数，例如 `1920x1080`。工具按指定像素原样提交 |
| `quality` | `low`、`medium`、`high`、`xhigh`、`max`、`auto` |
| `output_format` | 静态图请求可填 `png`、`jpeg`、`webp`，默认 `png`。文字生成 GIF 使用 `gif` |
| `n` | 按工具的单图请求填 `1` |

一键工具的静态图默认传 `size=2048x2048`、`quality=high`；`size=auto` 时模型根据提示词选择尺寸。`xhigh` 和 `max` 适用于 GPT Image 2.6 和 2.5。指定其他质量档时，工具按原值提交。

### 把分辨率换成 `size`

GPT Image 的 `size` 填像素。下面的 8K 写法是请求示例，上游能否受理尚未验证。

| 用户要求 | `size` |
| --- | --- |
| 1K 方图 | `1024x1024` |
| 1K 横图 | `1536x1024` |
| 1K 竖图 | `1024x1536` |
| 2K 方图 | `2048x2048` |
| 2K 横图 | `2048x1152` |
| 2K 竖图 | `1152x2048` |
| 4K 横图 | `3840x2160` |
| 4K 竖图 | `2160x3840` |
| 8K 横图 16:9 | `7680x4320` |
| 8K 竖图 9:16 | `4320x7680` |

### 给脚本选择符合比例的像素

下表是直接调用 API 的小图示例。

| 比例 | `size` |
| --- | --- |
| 1:1 | `1024x1024` |
| 3:2 | `1152x768` |
| 2:3 | `768x1152` |
| 3:4 | `768x1024` |
| 4:3 | `1024x768` |
| 4:5 | `768x960` |
| 5:4 | `960x768` |
| 9:16 | `720x1280` |
| 16:9 | `1280x720` |
| 21:9 | `1344x576` |
| 9:21 | `576x1344` |
| 3:1 | `1536x512` |
| 1:3 | `512x1536` |

GPT Image 只给比例时，一键工具按型号默认长边换算。例如 GPT Image 2.6 的 `21:9` 用 `2016x864`，`4:1` 用 `2048x512`。给出具体像素时直接采用该值。Muse Image 2.0 可直接提交画幅，如 `size: "16:9"`；未指定尺寸时省略 size。

### 生成 GIF 动图 {#gif}

在 Codex 中安装生图工具后，直接说 `画一个红色立方体旋转的循环 GIF 动图`。Skill 自动使用 2.6 Flare；说“用 2.6 Sunburst”则使用 Sunburst。GIF 只支持文字生成，不接参考图或修图。

自己调用时，向 `POST https://api.usegoodai.com/v1/images/generations` 发送 JSON，请求头仍为 `Authorization: Bearer <API_KEY>`，并设置 `Content-Type: application/json`：

```json
{
  "model": "gpt-image-2.6-flare",
  "prompt": "一个红色立方体绕竖直轴旋转一周，白色背景，固定镜头，无缝循环，不要文字。",
  "output_format": "gif",
  "size": "auto",
  "quality": "low",
  "n": 1,
  "frame_count": 9,
  "frame_duration_ms": 200
}
```

改用 Sunburst 时只替换模型名。将 `data[].b64_json` 解码，得到 GIF 时直接保存为 `.gif`，无需本地拼帧。通用解码方法见 [生图 API](/images/image-generation)。

<div style="overflow-x: auto" tabindex="0" role="region" aria-label="GIF 请求参数，可左右滚动">

| API 参数 | 原生工具参数 | 填写方法 |
| --- | --- | --- |
| `output_format` | `--output-format gif` | 必须显式开启 GIF，默认仍为静态 PNG |
| `size` | `--size auto` | GIF 默认自动尺寸；固定 `512x512` 在两个模型的本站测试中均失败，先用自动尺寸 |
| `quality` | `--quality low` | GIF 默认 `low`，先用来验证动作和循环效果 |
| `frame_count` | `--frame-count` | 可选，默认请求 9 帧，至少 2 帧 |
| `frame_duration_ms` | `--frame-duration-ms` | 可选，填正整数毫秒，默认每帧 200 毫秒 |

</div>

**帧数和时长目前不能精确控制。** 本站曾用上述两个型号生成循环 GIF。工具原样保存成品，不自动重试、改帧率或补帧。

## GPT Image 2.5 {#gpt-image-2-5}

`gpt-image-2.5-flare`、`gpt-image-2.5-sunburst` 继续支持原有静态生图、参考图、修图和六档质量，尺寸按上面的静态图表填写。一键工具不再默认选择它们；明确写出模型名时使用。不开放 GIF 参数。

## GPT Image 2

静态图常用质量档为 `low`、`medium`、`high`、`auto`。其他质量档由上游判断是否受理。

## GPT Image 1K TH

工具默认请求 `1024x1024`、`high`。常用质量填 `low` 或 `high`。本站此前用 1K 方图出图成功，2K、4K 和其他比例曾被拒绝。工具会传递你指定的尺寸和质量。

## Grok Imagine Image 2.0 {#grok-imagine}

| 参数 | 写法 |
| --- | --- |
| `model` | `grok-imagine-image-2.0` |
| `size` | `1K`、`2K`、`4K` |
| `aspect_ratio` | `1:1`、`16:9`、`9:16`、`4:3`、`3:4` |
| `quality` | `low`、`medium`、`high`；不填使用模型默认值 |
| `n` | 每次请求填 `1` |
| `response_format` | `b64_json` 或 `url` |

1K、2K、4K 表示请求的长边档位，文生图默认 `1K`、`1:1`。4K 可以由生成结果缩放得到，不代表原生 4K。

参考图和修图使用 `POST /v1/images/edits`，以 multipart 上传单张 `image` 或多张 `image[]`。工具默认不传尺寸、比例和质量。明确指定时才传给上游，这些字段在修图时能否生效尚未验证。Grok 没有指定输出文件格式的字段。

## 读取返回的图片

- `/v1/images/generations`、`/v1/images/edits` 返回后，遍历 `data[]`，优先解码当前项的 `b64_json`，无有效编码时再取该项的 HTTPS `url`
- Gemini 原生异步和 Images 异步（包括 Muse Image 2.0）按原任务号查询，从完成结果的 `result.data[].url` 下载有效成品

只从相应的结果字段取件。SVG 任务的位图预览可单独保存，SVG 原件以实际内容为准。下载文件时省略 API Key。

逐项保存有效原件，按文件内容选用 PNG、JPEG、WebP、GIF 或 SVG 扩展名。SVG 作为文件单独保存。某项失败时保留其他成品，分项说明原因。没有有效图片时报错，不写空文件，不自动重新提交生图请求。
