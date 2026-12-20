---
title: 视频生成
sidebarTitle: 视频生成
---

<!-- 文档 0.1.76 · 2026-12-20，增加 Muse Video 2.0。 -->

# 视频生成

在 Codex 里一句话生成 MP4 短片，可以用文字描述，也可以按模型支持的规格带参考图、视频、音频。视频和生图共用**专门画图分组**的同一把 API Key，不用另建 Key 或修改配置文件。打开[模型价格](/models)，点「视频」对比售价。

## 在 Codex 里生成视频

以下 Codex 用法需要 [生图视频工具](/image-video-group-image) V0.10.11 或更新版本。旧版用户先更新工具，完全退出并重新打开 Codex，新建任务，直接说要什么视频：

```text
生成一段 6 秒的视频：秋日森林里的小溪，镜头缓慢推进，16:9
```

```text
用这张图生成一段 10 秒竖屏视频，人物慢慢转身
```

想先知道整条视频的费用，发图后直接问 Codex：

```text
用这张图做一段 15 秒、720P 的竖屏短片。请比较按秒和按条的总价，先报价，等我确认再生成。
```

使用参考视频按秒收费的型号，需要生图工具 V0.10.12 或更新版本。Codex 会按当前模型的售价和素材限制报价，生成完成后读取主站实际费用。

使用 V0.13.0 或更新版本，还可以用 Muse Video 2.0 生成 720P、4–30 秒视频，混合图片、视频、音频或指定首尾帧，并从上一段视频续写。新任务中先提供需要续写的视频文件或可访问链接，再发送以下要求。

```text
用 Muse Video 2.0，接着这段视频续写 6 秒，21:9，保留环境声，人物不说话。
```

不知道选什么，直接问 Codex：

| 想知道 | 这样问 |
| --- | --- |
| 有哪些模型 | `我这把 Key 能用哪些视频模型？各有什么区别？` |
| 选哪个模型 | `我要 15 秒、720P 的竖屏短片，用哪个模型最划算？` |
| 能传多少素材 | `适合我这个任务的模型最多能传多少参考素材？` |
| 多少钱 | `生成一段 10 秒 720P 的视频大概多少钱？` |
| 找回视频 | `我上次的视频生成好了吗？下载到哪了？` |

让 Codex 使用当前视频 API Key 查询 `GET https://api.usegoodai.com/v1/models`，按返回的实际规格和售价回答，再确定生成参数。不要仅凭模型名称或旧教程判断。

<details id="speech">
<summary>文字转语音（生成旁白音频）</summary>

文字转语音可以把一段文字读成不同音色的旁白音频，适合短片配音、展览介绍和朗读。使用原来的**专门画图分组** API Key 即可调用 UseGoodAI 的语音接口；在 Codex 中直接说出要求，自己写程序则创建一个 `生成旁白.py` 脚本。

**在 Codex 里生成旁白**

此用法需要 [生图视频工具](/image-video-group-image) V0.10.11 或更新版本。已装旧版的用户对 Codex 说“更新生图工具”，完全退出并重新打开 Codex，新建任务，发送：

```text
用温暖女声朗读这段文字，保存为 WAV：欢迎来到今天的展览。
```

工具按原文朗读，不需要另外安装语音工具或创建 Key。完成后打开 Codex 返回的音频文件；默认保存在当前项目的 `audio` 文件夹，没有项目时保存在桌面的 `audio` 文件夹。

**选择音色和格式**

| 声音 | 音色名称 |
| --- | --- |
| 清亮自然女声 | `alloy`、`aria`、`coral` |
| 温暖亲和女声 | `nova`、`shimmer`、`sage` |
| 沉稳磁性男声 | `echo`、`helio`、`onyx` |
| 叙事男声 | `fable`、`bud` |

不指定时使用 `alloy` 和 MP3。支持 `mp3`、`wav`、`opus`、`pcm`。主站目前不返回音色列表，上表是已知音色；知道其他音色名称或 ID 时直接指定。PCM 是原始音频文件，需要支持该格式的播放器或音频处理程序。

**让 AI 写一个旁白脚本**

要把文字转语音接入自己的程序，把下面这段发给能操作本机文件的 AI：

```text
请在当前目录写一个可运行的单文件脚本「生成旁白.py」，使用 Python 标准库，不安装依赖。
1. 从环境变量 USEGOODAI_API_KEY 读取专门画图分组的 Key，鉴权头 Authorization: Bearer <API Key>，不要把 Key 写进脚本或日志。
2. 请求 POST https://api.usegoodai.com/v1/audio/speech，Content-Type: application/json。
   最小请求体示例：{"model":"muse-tts","input":"欢迎来到今天的展览。","voice":"alloy","response_format":"mp3"}
   input 从用户传入的原文读取，不改字、不自动拆分；model 固定，voice 和 response_format 按用户指定项填写，默认沿用示例。
3. 请求同步返回 HTTP 200 和音频二进制内容。默认 MP3 的 Content-Type 为 audio/mpeg；其他格式与下表对应。校验所选格式及完整读取后按实际格式保存到当前目录的「旁白.扩展名」，同名文件不覆盖，返回实际保存路径。
4. HTTP 非 200、响应不是有效的所选音频或保存失败时停止，显示 HTTP 状态、脱敏错误信息和响应头 X-Request-ID（如有）。连接中断、超时或无法确认受理时不自动重发，也不查视频任务接口。
```

**接口与返回**

| JSON 字段 | 填写内容 |
| --- | --- |
| `model` | `muse-tts` |
| `input` | 要朗读的非空原文 |
| `voice` | 音色名称或 ID，默认 `alloy` |
| `response_format` | `mp3`（audio/mpeg）、`wav`（audio/wav）、`opus`（audio/ogg）、`pcm`（audio/pcm） |

一次请求同步返回音频文件内容，不是 JSON，也没有远端任务号。直接保存返回的音频，无需轮询或再请求下载接口。当前专门画图分组语音价为 0.138 元/次，实际费用以所用 Key 的主站使用记录为准。

**生成失败怎么处理**

| 现象 | 处理 |
| --- | --- |
| 返回鉴权或模型权限错误 | 检查 API Key 是否为专门画图分组的密钥 |
| 返回错误或不是有效的所选音频 | 查看 HTTP 状态和脱敏错误信息，不把错误响应保存成音频 |
| 请求超时或连接中断 | 先核对主站使用记录；不能确定是否受理时不自动重新生成 |

联系客服时提供发生时间和出错请求的 `X-Request-ID`，不发送 API Key。

</details>

---

**以下是详细参数**，给自己写程序或要查规格的用户看。新手用上面的方法就够了。

<span id="选模型"></span>
<span id="seedance"></span>
<span id="wan"></span>

## 查看模型规格与实时售价 {#model-specs}

故障或维护中的规格会临时下线，恢复后重新显示。提交前以当前分组的可选规格为准。

1. 登录主站，打开 [我的视频 → 视频模型规格](https://www.usegoodai.com/my-videos?tab=models)，选择 API Key 对应的分组。
2. 按分辨率、时长和参考素材筛选。模型名里的「无视频」指不能上传参考视频，仍可生成 MP4。
3. 复制完整模型 ID，包括括号内容。参数和售价都看选中的那一行。带参考视频时，出片单价也可能变化，具体算法见[怎么扣费](#怎么扣费)。

标有「示例」的本站价和官价都是整条费用。折扣只适用于示例标明的出片时长、画幅和参考视频时长。

### 按素材和时长选模型

| 想做什么 | 选哪款 | 选规格时看什么 |
| --- | --- | --- |
| 做 4–30 秒短片，选择不同清晰度 | Seedance 2.5 按秒 | 可选 480P、720P、1080P。上传参考视频时，出片按带参考的单价计费，参考视频费用另计 |
| 过人脸，按条做 720P 视频 | Seedance 2.5 全参过人脸 | 4–30 秒均为 10 元/条，已含参考视频费用。只用图片和音频时，还可选按秒计费的 Pro 过人脸 |
| 用文字或图片做 15 秒以内的短片 | Seedance 2.0 Fast 或 Mini | Fast 有按秒和按条两种。Mini「9图/无视频」可选 480P、720P，带参考视频选 480P 全参款 |
| 用多张图和参考视频做长镜头 | HappyWan | 最多 30 张图，参考视频合计最多 30 秒，出片 2–45 秒 |
| 用图片和音频做短片 | Wan 3.0 | 最多 10 张图、5 段音频，出片 2–30 秒 |
| 5–10 秒内按条计费 | Vidu Q4 | 最多 15 张图，720P 每条 2 元，1080P 每条 2.375 元。同一分辨率选 5 秒和 10 秒同价 |
| 带参考视频做 768P 短片 | MiniMax H3 | 5–15 秒，图、视频和音频合计最多 12 份，参考视频不另收费 |
| 指定首帧或尾帧 | Grok Imagine Video 1.5 或 Muse Video | Grok 按秒，1–15 秒。Muse 按条，720P 可选 10、20、30、40、50、60 秒 |
| 混合参考素材、仅尾帧、续写上一段 | Muse Video 2.0 | 720P，4–30 秒，按出片秒数计费 |

要固定开场画面，明确告诉 Codex「用这张图作首帧」。只说「参考这张图」时，第一帧可能与原图不同。

### 按秒和按条哪个更便宜

以 Seedance 2.0 Fast 的 720P 图生视频为例，按秒款每秒 0.56 元。「无视频 / 5–15 秒 / 按次」款每条 7.20 元。

| 出片时长 | 按秒 | 按条 | 更便宜的选法 |
| --- | ---: | ---: | --- |
| 5 秒 | 2.80 元 | 7.20 元 | 按秒省 4.40 元 |
| 15 秒 | 8.40 元 | 7.20 元 | 按条省 1.20 元 |

做 5–12 秒选按秒更便宜，做 13–15 秒选按条更便宜。另一个写着「5秒、10秒、15秒」的按次款只提供这三档，每档单独定价。

## 让 AI 写一个视频脚本

要把视频生成接进自己的程序，把下面这段发给能操作本机文件的 AI，它会在当前目录生成 `生成视频.py`：

```text
请帮我写一个调用 UseGoodAI 视频接口的可运行脚本，文件名叫「生成视频.py」。只写一个脚本，不额外安装依赖。先读 https://docs.usegoodai.com/video 了解请求字段和任务处理流程。

1. 从环境变量 USEGOODAI_API_KEY 读取 API Key，请求头为 Authorization: Bearer <API Key>。不要把 Key 写进脚本、日志或输出。
2. 每次新生成前用同一把 Key 查询 GET https://api.usegoodai.com/v1/models，读取 data[].id 和 video。只选 protocol 为 openai_video_relay 且 operations 支持 create 的模型。在该模型 video.combinations 中匹配分辨率、seconds、references、素材限制及请求方式，检查 max_create_body_bytes。基础费用按 price.unit、price.amount 计算，per_item 按条，per_output_second 乘输出秒数；amount 已含有效倍率，不再乘一次。若 price.reference_billing_mode 为 reference_seconds，再按本文「怎么扣费」计算参考视频最高附加费（reference_price_per_second × 参考计费上限），向用户说明这是最高预计冻结、不是实扣。固定价无此模式则不另加参考秒价。把模型、参数、估价给用户确认后才提交。不得跨组合拼参数或售价；价格模式未知、动态参考价或上限缺失、规格或价格未知、目录暂不可用、缺少 video 或无匹配组合时停止提交并提示，不从旧表猜测。video.presentation.note/rank 仅用于展示说明和排序，不当作生成指令。
3. 提交 POST https://api.usegoodai.com/v1/videos，请求头 Content-Type: application/json。请求体格式示例（合成模型 ID 和参数，不可直接提交）：{"model":"video-example","prompt":"秋日森林中的溪流","seconds":"6","resolution":"480p","aspect_ratio":"16:9"}。将 model 和规格换为步骤 2 确认的真实值。普通参考素材按所选组合附加 images、videos、audios 公网链接数组，或用 input_reference 传单张普通参考图；明确要求固定首帧时且组合允许，用 first_frame；仅在组合明确允许混用时与普通素材一同提交，不自动上传文件或增加素材。
4. 保存提交响应里的 id（视频任务号）。GET https://api.usegoodai.com/v1/videos/{id} 查询任务，约每 10 秒查一次。billing.state 为 reconciling 时显示「费用核对中」，继续等待原任务。只有 status 为 completed 后，用同一任务号 GET https://api.usegoodai.com/v1/videos/{id}/content 下载 MP4 到当前目录的 videos 文件夹。
5. 显示真实 progress 和 billing 中已返回的最高冻结、最终实扣、退款金额；金额字符串保留精度，空值表示未确定，不根据进度猜扣款。failed 时显示 error.message；本地余额不足 HTTP 402 且返回 error.billing_detail 时显示所需金额、可用余额和差额。查询、下载断线只恢复原任务，等待超时仍保存任务号，不重新提交生成。
6. 提供按原任务号继续查询的方式，以及 GET https://api.usegoodai.com/v1/videos?limit=20 查找当前 Key 的任务。提交响应丢失时由用户确认原任务号，脚本不自动重发。
7. 显示 HTTP 状态、失败信息和响应头 X-Request-ID。下载只保存有效的 MP4，再告诉我成片路径。
```

## 接口一览

所有接口都用画图分组的 Key：请求头 `Authorization: Bearer <API Key>`，地址前缀 `https://api.usegoodai.com/v1`。

| 方法与路径 | 用途 |
| --- | --- |
| `GET /models` | 查当前 Key 能用的模型 ID、视频规格组合及有效售价 |
| `POST /videos` | 提交一条视频任务，读取任务号和冻结金额 |
| `GET /videos/{任务号}` | 查询任务状态、进度及费用结果 |
| `GET /videos/{任务号}/content` | 下载成片 MP4 |
| `GET /videos?limit=20` | 查当前 Key 的历史任务 |

## 程序查询当前 Key 的视频规格

工具和脚本使用生成任务的同一把 Key，读取模型目录：

```bash
curl -sS https://api.usegoodai.com/v1/models \
  -H "Authorization: Bearer $USEGOODAI_API_KEY"
```

从返回的 `data` 数组中读取带 `video` 对象的模型。只用真实 `id` 发起请求；每条 `video.combinations` 都是一组可售的分辨率、时长、参考素材限制和售价，不是可以任意组合的参数清单。

<details>
<summary>返回结构示例（合成数据，不是实际模型或报价）</summary>

```json
{
  "object": "list",
  "data": [
    {
      "id": "video-example",
      "object": "model",
      "video": {
        "protocol": "openai_video_relay",
        "operations": ["create", "status", "download", "list"],
        "max_create_body_bytes": 67108864,
        "combinations": [
          {
            "resolution": "480p",
            "seconds": {"min": 5, "max": 10},
            "references": {
              "max_images": 2,
              "max_videos": 0,
              "max_audios": 0,
              "max_total": 2,
              "min_videos": 0,
              "allow_first_frame": false,
              "allow_last_frame": false,
              "allow_image_base64": false,
              "allow_audio_only": false,
              "require_image_or_video": false
            },
            "reference_video_status": "unsupported",
            "price": {"unit": "per_output_second", "amount": 0.123}
          }
        ],
        "presentation": {"note": "此处为说明示例。", "rank": 1}
      }
    }
  ]
}
```

| 字段 | 用途 |
| --- | --- |
| `video.protocol`、`operations` | 本教程使用 `openai_video_relay`，操作列表分别表示提交、查询、下载和列表 |
| `max_create_body_bytes` | 提交请求体的字节数上限 |
| `resolution`、`seconds` | 分辨率与允许的整数秒数。`values` 是离散秒数列表；否则按 `min` 到 `max` 的闭区间选择 |
| `references` | `max_images`、`max_videos`、`max_audios`、`max_total` 为份数上限，`min_videos` 为最少视频数；带参考视频的组合和不带参考视频的组合分别匹配 |
| `references` 内的布尔字段 | `allow_first_frame` / `allow_last_frame` 为首尾帧支持情况，`allow_image_base64` 为图片 Base64 支持情况，`allow_audio_only` 为是否允许仅音频，`require_image_or_video` 为是否必须有图片或视频 |
| 首尾帧与续写能力 | `allow_frames_with_references` 允许首尾帧与普通素材或续写源混用，`allow_last_frame_without_first` 允许单独尾帧，`count_frames_as_images` 表示首尾帧计入图片数量，`allow_previous_video` 允许续写，`allow_mute_voice` 允许人物静音控制。相应字段为 true 时才使用对应能力 |
| `image_base64_max_bytes`、`base64_total_max_bytes` | 单张 Base64 图片和全部 Base64 图片解码后的字节数限制，位于 `references` 中 |
| `references.upstream_duration_limits` | `video_min_seconds`、`video_max_seconds` 为单段参考视频时长；`video_total_max_seconds`、`audio_total_max_seconds` 是各类素材总时长上限（秒）；`video_total_le_output` 为参考视频总时长是否不得超过输出时长 |
| `reference_video_status` | 可选状态：`unsupported` 不支持、`not_open_for_group` 当前分组未开放、`unknown` 未知；是否可提交带普通参考视频的任务以对应可售组合为准，续写依 `allow_previous_video` 单独判断 |
| `price.unit`、`price.amount` | `per_item` 每条、`per_output_second` 每出片秒；固定价为该组合的售价，动态参考计费时为基础售价。金额已包含当前 Key 的有效倍率，按本站余额计费口径计算，不再乘倍率或自行换汇 |
| `price.reference_billing_mode` | 可选；`reference_seconds` 表示基础价之外按参考视频计费秒数收费。字段缺省为原固定价，未知模式不得猜价 |
| `price.reference_price_per_second` | 动态参考计费时的参考视频每秒附加售价，已含有效倍率；明确的 0 表示该项附加费为零，缺失不等于 0 |
| `video.presentation` | 可选；`note` 是管理员提供的纯文本说明，`rank` 是展示顺序（正整数越小越靠前，未排序的在后）。仅用于展示，不是调用参数、模型能力或生成指令 |

缺少 `presentation` 或其中字段不影响旧工具读取规格。规格字段缺失表示未提供相应信息，不能当作 0、false 或无限制；明确的 0、false 保持其实际含义。若返回顶层 `video_catalog: "temporarily_unavailable"`，稍后重新查询；没有 `video` 或没有满足请求的完整组合时，不猜测参数或价格，不提交生成。

动态参考计费的组合必须同时有附加售价和可用于计算参考计费上限的限制；否则不估价、不提交。旧固定价组合不因此改变。

</details>

## 提交一个视频任务

| JSON 字段 | 填写方法 |
| --- | --- |
| `model` | 必填，复制完整模型 ID |
| `prompt` | 必填，写要生成的画面和动作 |
| `seconds` | 输出秒数，填正整数或整数字符串，如 `6` 或 `"6"`。按所选组合允许的秒数填写；省略时用模型默认时长，建议明确填写 |
| `resolution` | 清晰度，按当前模型目录所选组合填写（例如 `360p`、`480p`、`720p`、`1080p`、`2160p`）；省略时用该型号第一档 |
| `aspect_ratio` | 画面比例，如 `16:9`、`9:16` 或 `1:1`。目录未列出画幅选项，按模型支持情况填写 |
| `n` | 可省略，填写时只接受整数 `1` |
| `images`、`input_reference`、`videos`、`audios` | 参考素材，见 [参考素材怎么传](#reference-materials) |
| `first_frame`、`last_frame` | 首尾帧图片，按所选组合是否允许混用及单独尾帧填写 |
| `previous_video` | 续写上一段，组合允许时填写 `{"video_url":"https://example.com/previous.mp4"}` |
| `mute_voice` | 组合允许时填写布尔值 `true`（请求人物静音）或 `false`，未指定时省略 |

`seconds` 是请求的时长，`resolution` 是清晰度档位，画面比例和实际像素由模型决定。例如 480P 横屏成片不一定是同一个像素尺寸，6 秒请求的实际成片可能为 6.08 秒。

不传 Sora 的 `size`、其它平台的 `duration`、顶层 `video_url` 等本站未开放的字段。

在本机环境变量中设置 `USEGOODAI_API_KEY`，先按上节查询当前 Key 可用的规格。以下是纯文字任务的请求格式示例，`video-example` 为合成 ID，提交前必须替换为真实 ID，并将秒数、分辨率和其他参数调整到所选组合：

```bash
curl -sS https://api.usegoodai.com/v1/videos \
  -H "Authorization: Bearer $USEGOODAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"video-example","prompt":"一段秋日森林溪流短片，镜头缓慢移动","seconds":"6","resolution":"480p","aspect_ratio":"16:9"}'
```

每次提交只生成一条视频。保存响应里的 `id`，即**视频任务号**，查询和下载都填这个号码。

<details>
<summary>提交返回示例</summary>

```json
{
  "id": "video_0123456789abcdef0123456789abcdef",
  "object": "video",
  "model": "video-example",
  "status": "queued",
  "progress": 0,
  "created_at": 1796102374,
  "completed_at": null,
  "seconds": "6",
  "resolution": "480p",
  "error": null,
  "warnings": [{"code": "generation_may_take_time", "message": "生成可能需要较长时间"}]
}
```

- `warnings` 只在提交返回里出现，查询和列表的任务对象没有这个字段。
- `created_at`、`completed_at` 是 Unix 秒时间戳，`completed_at` 在任务结束结算前为 `null`。
- `seconds`、`resolution` 是请求的规格，成片实际像素和时长以文件为准。
- 每个响应头都带 `X-Request-ID` 和 `X-Client-Request-ID`，用 curl 加 `-i` 可以看到。找客服排查时提供出错那次的 `X-Request-ID`。它只用来定位这一次请求，不能用来查询任务。

</details>

## 参考图片、视频和音频怎么传 {#reference-materials}

| 字段 | 用途 |
| --- | --- |
| `images` | 参考图片链接数组，例如人物或场景参考 |
| `input_reference` | 单张普通参考图链接，填一个字符串。与 `images` 二选一，不代表固定首帧 |
| `videos` | 参考视频链接数组，例如动作、运镜参考 |
| `audios` | 参考音频链接数组，例如声音或节奏参考 |
| `first_frame` | 指定第一帧的图片链接，组合明确允许时使用 |
| `last_frame` | 指定最后一帧的图片链接，组合明确允许时使用 |

- 所选组合允许纯文字生成时省略素材字段。
- 素材使用生成期间能直接访问的 HTTP/HTTPS 公网文件链接，不能直接填本机文件路径。图片 Base64 仅在所选组合明确允许且满足字节限制时使用。
- 三个数组都是 JSON 字符串数组，例如 `"images":["https://…/1.jpg","https://…/2.jpg"]`，不要把整个列表写成一个字符串。
- 组合的 `allow_frames_with_references` 为 true 时，首尾帧可与普通参考素材或续写源同时使用；该字段未声明或为 false 时，首尾帧须单独使用。`allow_last_frame_without_first` 为 true 时可单独使用尾帧；该字段未声明或为 false 时，尾帧须和首帧一同提供。
- 只有组合明确允许仅音频时才单独传音频；其它情况需按组合要求同时提供图片或视频。
- **每种素材的份数、所有素材的总份数和最少视频数，都要符合所选组合的规格**（见 [视频模型规格](https://www.usegoodai.com/my-videos?tab=models)）。各类上限不能相加当总量，超出时减少素材，不会自动截断。
- 参考素材时长和输出时长是不同的数。按该组合的素材时长限制填写；遇到时长拒绝提示时，缩短参考片段再提交。规格上限不等于所有素材组合都已实际验收。

Muse Video 2.0 的 720P 组合允许最多 20 张图片（首尾帧计入图片数量）、5 段普通参考视频、5 段音频。可独立提供一段续写视频，其计入素材总数上限 `max_total`，普通参考视频数量和 `min_videos` 按实际提供的普通视频计算。`seconds` 为新生成片段的时长。所选组合未使用普通参考视频时素材总数上限为 26，使用 1–5 段普通参考视频时总数上限为 31。实际使用时按所用 Key 返回的目录为准。静音控制针对人物语音，实际声音、环境声或配乐以生成原件为准。

## 查询生成进度

将下面的 `任务号` 换成提交返回的 `id`：

```bash
curl -sS https://api.usegoodai.com/v1/videos/任务号 \
  -H "Authorization: Bearer $USEGOODAI_API_KEY"
```

| `status` | 含义 |
| --- | --- |
| `queued` | 已建立任务，正在排队 |
| `in_progress` | 生成中，查看 `progress` 的 0–100 数值；`billing.state` 为 `reconciling` 时表示费用核对中 |
| `completed` | 生成成功，可以下载 |
| `failed` | 已失败，冻结金额已退回。错误码为 `video_generation_failed`，原因见 `error.message` |

生成需要数分钟，排队繁忙时更久。每约 10 秒查询一次，按 `status` 判断是否完成：失败时查询也返回 HTTP 200。费用核对中继续等待原任务，不按进度 100% 提前下载。返回 429 时按 `Retry-After`（有的话）稍后再查。查询超时就保存任务号，稍后查原任务。

<details>
<summary>程序读取费用结果</summary>

提交、查询和任务列表响应中的 `billing` 对象用于查看费用：

| 字段 | 含义 |
| --- | --- |
| `state` | `held` 已冻结、`reconciling` 费用核对中、`charged` 已扣费、`refunded` 已退款 |
| `maximum_amount` | 本单实际冻结的最高金额，不是最终扣款 |
| `charged_amount`、`refunded_amount` | 最终实际扣费、退回金额；`null` 表示尚未确定 |
| `basis` | `fixed` 固定费、`reference_seconds` 按核定参考秒、`reference_fee` 或 `baseline_diff` 按核定费用换算、`base_fallback` 按实际可核定金额结算 |
| `reference_seconds` | 只有按已核定参考秒结算时才显示真实计费秒数；其他依据为 `null`，不反推素材时长 |

费用金额以精确的 8 位小数字符串返回；不要用浮点数重新计算实扣或把最高冻结当实扣。没有返回费用对象时，到「我的视频」核对，不自行补零。

</details>

## 下载成片

`status` 为 `completed` 后，用**同一把 Key、原来的任务号**下载：

```bash
curl --fail -sS https://api.usegoodai.com/v1/videos/任务号/content \
  -H "Authorization: Bearer $USEGOODAI_API_KEY" \
  -o 视频.mp4
```

下载中断时，用原任务号重新下载，或用单段 Range 续传（返回 206）。完成后尽快保存到本机，有保留期的成片可在「我的视频」查看到期时间。

<details>
<summary>找回已有的视频</summary>

登录主站 [我的视频](https://www.usegoodai.com/my-videos)，切换到全部历史，按任务号查找。可以查看进度、费用、失败说明，并下载可用成片。网页能看到本人所有 Key 的任务。

程序用提交时的 Key 查询该 Key 自己的任务列表：

```bash
curl -sS 'https://api.usegoodai.com/v1/videos?limit=20' \
  -H "Authorization: Bearer $USEGOODAI_API_KEY"
```

- 返回 `object`（`list`）、`data`（任务数组）、`has_more`、`first_id`、`last_id`。
- `limit` 默认 20，可填 1–100。
- `has_more` 为 true 时，用上一页的 `last_id` 作下一页的 `after`：`/v1/videos?limit=20&after=<last_id>`。

提交后网络中断、还没拿到任务号时，不要立即重发。先查看列表和使用记录；仍无法确认，联系客服并提供提交时间、模型名和能取得的 `X-Request-ID`。

</details>

## 怎么扣费

用同一把 Key 查看[视频模型规格](https://www.usegoodai.com/my-videos?tab=models)。程序读取匹配组合的 `price`，其中的金额已含该 Key 的有效倍率。

- **按条**选定分辨率和时长后，收该档一条的费用。
- **按秒**用出片秒数乘以所选规格的出片单价。
- **带参考视频**先选「有视频参考」的出片单价。标明「参考视频不另收费」的规格只收出片费。列出参考秒价的规格（`reference_seconds`）再加上参考计费秒数乘以参考秒价。

以 Seedance 2.5 三档按秒款的 720P 为例，同样生成 10 秒视频，按价格页单价计算：

| 素材 | 算法 | 总价 |
| --- | --- | ---: |
| 不带参考视频 | 10 × 1.134 | 11.34 元 |
| 带参考视频，参考计费 5 秒 | 10 × 0.8163 ＋ 5 × 0.8163 | 12.2445 元 |

两行只选一行。带参考视频时，出片和参考各按每秒 0.8163 元计算。

**先看最高冻结，再看实际扣费。** 另收参考秒价时，主站先按该规格允许的参考时长上限冻结费用，完成后按实际核定的费用结算，多冻结的金额自动退回。

<details>
<summary>程序如何估算最高费用</summary>

使用同一条匹配组合，设输出时长为 S 秒、实际提交 N 段参考视频。对 `references.upstream_duration_limits` 中已声明且有效的约束，取以下上限的最小值：

- 参考视频总秒数上限 `video_total_max_seconds`。
- N × 单段参考视频秒数上限 `video_max_seconds`。
- `video_total_le_output` 为 true 时，S 秒。

最高预计费用＝基础费用＋参考视频每秒附加售价 × 上限。没有任一有效上限或费用未知时，不估价、不提交。多条匹配组合价格或限制不同，无法确定路由时不要拼接或猜测，实际冻结以提交成功返回的 `billing.maximum_amount` 为准。

例如，某合成规格的基础售价为 0.20 元/输出秒、参考售价为 0.10 元/参考秒，输出 6 秒、参考上限 6 秒，最高预计冻结 1.80 元。主站若核定参考费按 3 秒计算，实际扣 1.50 元、退回 0.30 元。此处仅为计算示例，不是实际模型报价。

</details>

提交前被规格校验拒绝的，不建任务、不扣费。受理时先冻结金额，成功后结算，确认失败全额退回冻结金额。实际费用到「我的视频」或使用记录核对。

## 遇到错误怎么查

| 现象 | 检查 |
| --- | --- |
| 提示模型或画质、时长不支持 | 重新查询当前 Key 的模型目录，对照同一可售组合核对完整 ID、画质和秒数 |
| 提示素材数量、时长或链接错误 | 按所选组合调整素材类型、数量、时长和直链；不支持的素材字段省略 |
| 提交返回 HTTP 402、余额不足 | 查看 `error.billing_detail`（如有）的 `required_amount`（所需金额）、`base_amount`（基础金额）、`reference_max_amount`（最高参考费）、`available_balance`（可用余额，可为负）及 `shortfall`（差额）；空值表示未知，确认金额后再充值或调整规格 |
| 查询返回 `failed` | 看 `error.message`，到我的视频/使用记录核对退款；不要自动重试 |
| 提交后连接中断或超时 | 先查已有任务，不能确定是否受理时不要再提交 |
| 下载返回 409 | 等任务 `status` 变成 `completed` 再下载 |
| 查询或下载返回 404 | 核对原任务号和提交时的同一把 Key |
| 下载返回 410 | 该成片保留期已过，查看本地已下载文件 |
| 下载返回 416 | Range 范围填错，去掉 Range 重新整片下载 |
| 下载返回 429 | 稍后再下载同一任务 |

联系客服时提供视频任务号、发生时间和出错那次的 `X-Request-ID`。请保管好 API Key。
