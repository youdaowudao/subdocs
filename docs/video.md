---
title: 视频生成
sidebarTitle: 视频生成
---

<!-- 2026-12-01 文档版本 0.1.50。 -->

# 视频生成

在 Codex 里一句话生成 MP4 短片，可以用文字描述，也可以带参考图、视频、音频。视频和生图共用**专门画图分组**的同一把 API Key，装过 [生图视频工具](/image-video-group-image) 就能直接用，不用另建 Key。价格看 [模型价格 → 视频](/models)。

## 在 Codex 里生成视频

没装工具先按 [安装生图视频工具](/image-video-group-image) 装好，再在 Codex 新建任务，直接说要什么视频：

```text
生成一段 6 秒的视频：秋日森林里的小溪，镜头缓慢推进，16:9
```

```text
用这张图生成一段 10 秒竖屏视频，人物慢慢转身
```

不知道选什么，直接问 Codex：

| 想知道 | 这样问 |
| --- | --- |
| 有哪些模型 | `视频有哪些模型？Seedance 2.0 和 2.5 有什么区别？` |
| 选哪个模型 | `我要 15 秒、720P 的竖屏短片，用哪个模型最划算？` |
| 能传多少素材 | `seedance2.5 最多能传几张参考图、几段视频和音频？` |
| 多少钱 | `生成一段 10 秒 720P 的视频大概多少钱？` |
| 找回视频 | `我上次的视频生成好了吗？下载到哪了？` |

Codex 回答参数问题前，把本页网址 `https://docs.usegoodai.com/video` 发给它，它读完就能按下面的参数回答。

---

**以下是详细参数**，给自己写程序或要查规格的用户看。新手用上面的方法就够了。

## 选模型

当前有两个系列，共 13 个模型。各模型的时长、画质和素材上限见文末 [各系列模型参数](#model-specs)，价格见 [模型价格 → 视频](/models)。

| 系列 | 模型数 | 时长 | 画质 | 参考素材最多 |
| --- | --- | --- | --- | --- |
| [Seedance](#seedance) | 12 | 4–30 秒 | 480P、720P、1080P | 30 图、10 视频、10 音频 |
| [Wan 3.0](#wan) | 1 | 4–30 秒 | 480P、720P | 10 图、5 视频、5 音频 |

- 快速出片选 Seedance 2.0 Fast，低成本预览选 Mini。
- 要 30 秒长视频选 Seedance 2.5 或 Wan 3.0。
- Fast 720P 有按秒和按条两个型号，按条型号只接受 5、10、15 秒。

模型 ID 括号里依次写着：上游标注的版本特点（满血、全参、原生过真人等）/ 参考素材上限 / 时长范围 / 画质 / 计费方式。调用时复制完整 ID，不要删改括号内容。

## 让 AI 写一个视频脚本

要把视频生成接进自己的程序，把下面这段发给能操作本机文件的 AI，它会在当前目录生成 `生成视频.py`：

```text
请帮我写一个调用 UseGoodAI 视频接口的可运行脚本，文件名叫「生成视频.py」。只写一个脚本，不额外安装依赖。先读 https://docs.usegoodai.com/video 了解字段和各模型参数。

1. 从环境变量 USEGOODAI_API_KEY 读取 API Key，请求头为 Authorization: Bearer <API Key>。不要把 Key 写进脚本、日志或输出。
2. 通过 GET https://api.usegoodai.com/v1/models 获取当前 Key 可用的模型名，按用户指定的模型原样填写。模型的画质、时长和素材上限查 https://docs.usegoodai.com/video，价格查 https://docs.usegoodai.com/models。
3. 提交 POST https://api.usegoodai.com/v1/videos，请求头 Content-Type: application/json。最小请求体示例：{"model":"seedance2.0-fast(满血/9图3视频3音频/5-15秒/480P/按秒)","prompt":"秋日森林中的溪流","seconds":"6","resolution":"480p","aspect_ratio":"16:9"}。若用户提供参考素材，按模型规格附加 images、videos、audios 三个公网链接数组，不自动上传文件或增加素材。
4. 保存提交响应里的 id（视频任务号）。GET https://api.usegoodai.com/v1/videos/{id} 查询任务，约每 10 秒查一次。completed 后用同一任务号 GET https://api.usegoodai.com/v1/videos/{id}/content 下载 MP4 到当前目录的 videos 文件夹。
5. 显示真实 progress。failed 时显示 error.message。查询、下载断线只恢复原任务，等待超时仍保存任务号，不重新提交生成。
6. 提供按原任务号继续查询的方式，以及 GET https://api.usegoodai.com/v1/videos?limit=20 查找当前 Key 的任务。提交响应丢失时由用户确认原任务号，脚本不自动重发。
7. 显示 HTTP 状态、失败信息和响应头 X-Request-ID。下载只保存有效的 MP4，再告诉我成片路径。
```

## 接口一览

所有接口都用画图分组的 Key：请求头 `Authorization: Bearer <API Key>`，地址前缀 `https://api.usegoodai.com/v1`。

| 方法与路径 | 用途 |
| --- | --- |
| `GET /models` | 查当前 Key 能用的模型 ID |
| `POST /videos` | 提交一条视频任务 |
| `GET /videos/{任务号}` | 查询任务状态和进度 |
| `GET /videos/{任务号}/content` | 下载成片 MP4 |
| `GET /videos?limit=20` | 查当前 Key 的历史任务 |

## 提交一个视频任务

| JSON 字段 | 填写方法 |
| --- | --- |
| `model` | 必填，复制完整模型 ID |
| `prompt` | 必填，写要生成的画面和动作 |
| `seconds` | 输出秒数，填正整数或整数字符串，如 `6` 或 `"6"`。按型号的时长范围填写；省略时用模型默认时长，建议明确填写 |
| `resolution` | 清晰度，小写 `480p`、`720p` 或 `1080p`，按型号所列档位填写；省略时用该型号第一档 |
| `aspect_ratio` | 画面比例，如 `16:9`、`9:16` 或 `1:1`。按型号支持情况填写 |
| `n` | 可省略，填写时只接受整数 `1` |
| `images`、`input_reference`、`videos`、`audios` | 参考素材，见 [参考素材怎么传](#reference-materials) |
| `first_frame`、`last_frame` | 首尾帧字段，当前 13 个模型均未开放 |

`seconds` 是请求的时长，`resolution` 是清晰度档位，画面比例和实际像素由模型决定。例如 480P 横屏成片不一定是同一个像素尺寸，6 秒请求的实际成片可能为 6.08 秒。

不传 Sora 的 `size`、其它平台的 `duration`、`video_url` 等本站未开放的字段。

在本机环境变量中设置 `USEGOODAI_API_KEY`，复制下面的命令即可提交一条满血 Fast 480P、6 秒的纯文字生成任务：

```bash
curl -sS https://api.usegoodai.com/v1/videos \
  -H "Authorization: Bearer $USEGOODAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"seedance2.0-fast(满血/9图3视频3音频/5-15秒/480P/按秒)","prompt":"一段秋日森林溪流短片，镜头缓慢移动","seconds":"6","resolution":"480p","aspect_ratio":"16:9"}'
```

每次提交只生成一条视频。保存响应里的 `id`，即**视频任务号**，查询和下载都填这个号码。

<details>
<summary>提交返回示例</summary>

```json
{
  "id": "video_0123456789abcdef0123456789abcdef",
  "object": "video",
  "model": "seedance2.0-fast(满血/9图3视频3音频/5-15秒/480P/按秒)",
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
| `input_reference` | 单张参考图链接，填一个字符串。与 `images` 二选一 |
| `videos` | 参考视频链接数组，例如动作、运镜参考 |
| `audios` | 参考音频链接数组，例如声音或节奏参考 |

- 纯文字生成时省略素材字段。
- 链接必须是生成期间能直接访问的 HTTP/HTTPS 公网文件链接。本机文件路径和 Base64 都不能用。
- 三个数组都是 JSON 字符串数组，例如 `"images":["https://…/1.jpg","https://…/2.jpg"]`，不要把整个列表写成一个字符串。
- 带参考音频时，同时提供该型号允许的图片或视频，只传音频会被拒绝。
- **每种素材的份数和所有素材的总份数，都要符合所选型号的规格**（见 [各系列模型参数](#model-specs)）。各类上限不能相加当总量，超出时减少素材，不会自动截断。
- 参考视频的总时长和输出时长是两个数。遇到时长拒绝提示时，缩短参考片段再提交。

## 查询生成进度

将下面的 `任务号` 换成提交返回的 `id`：

```bash
curl -sS https://api.usegoodai.com/v1/videos/任务号 \
  -H "Authorization: Bearer $USEGOODAI_API_KEY"
```

| `status` | 含义 |
| --- | --- |
| `queued` | 已建立任务，正在排队 |
| `in_progress` | 生成中，查看 `progress` 的 0–100 数值 |
| `completed` | 生成成功，可以下载 |
| `failed` | 已失败，冻结金额已退回。错误码为 `video_generation_failed`，原因见 `error.message` |

生成需要数分钟，排队繁忙时更久。每约 10 秒查询一次，按 `status` 判断是否完成：失败时查询也返回 HTTP 200。进度可能停留或跳跃，也可能从排队直接变成失败。返回 429 时按 `Retry-After`（有的话）稍后再查。查询超时就保存任务号，稍后查原任务。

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

登录主站 [我的视频](https://api.usegoodai.com/my-videos)，切换到全部历史，按任务号查找。可以查看进度、费用、失败说明，并下载可用成片。网页能看到本人所有 Key 的任务。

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

单价看 [模型价格 → 视频](/models)，实际费用按所用 Key 的分组价格和倍率计算。

- 按秒型号：请求的输出秒数 × 对应画质的每秒价。
- 按条型号：每条固定价。按条 Fast 720P 的 5、10、15 秒同价。
- 参考素材：已开放参考视频的型号，带参考视频时按同一输出单价计费。

提交前被规格校验拒绝的，不建任务、不扣费。受理时先冻结金额，成功后结算，确认失败退回冻结金额。实际费用到「我的视频」或使用记录核对。

## 遇到错误怎么查

| 现象 | 检查 |
| --- | --- |
| 提示模型或画质、时长不支持 | 重新复制模型 ID，按 [模型参数](#model-specs) 核对画质和秒数 |
| 提示素材数量、时长或链接错误 | 按该型号规格调整数量、时长和直链。Fast 720P（按秒）去掉 `videos` 字段 |
| 查询返回 `failed` | 看 `error.message`，到我的视频/使用记录核对退款；不要自动重试 |
| 提交后连接中断或超时 | 先查已有任务，不能确定是否受理时不要再提交 |
| 下载返回 409 | 等任务 `status` 变成 `completed` 再下载 |
| 查询或下载返回 404 | 核对原任务号和提交时的同一把 Key |
| 下载返回 410 | 该成片保留期已过，查看本地已下载文件 |
| 下载返回 416 | Range 范围填错，去掉 Range 重新整片下载 |
| 下载返回 429 | 稍后再下载同一任务 |

联系客服时提供视频任务号、发生时间和出错那次的 `X-Request-ID`。请保管好 API Key。

## 各系列模型参数 {#model-specs}

表中“合计”是图、视频、音频加起来的总份数上限。已实际满量出片的组合：满血 Fast 480P 的 9 图 + 3 视频 + 3 音频；其余型号的合计为当前配置上限，满量组合尚未验证。价格见 [模型价格 → 视频](/models)。

### Seedance {#seedance}

字节跳动的视频模型，共 12 个，分 2.0 和 2.5 两代。2.0 最长 15 秒，素材最多 9 图；2.5 最长 30 秒，素材最多 30 图，还有 1080P。

<details>
<summary>Seedance 2.0 Fast：快速出片（3 个）</summary>

| 模型 ID | 时长 | 画质 | 参考素材上限 | 说明 |
| --- | --- | --- | --- | --- |
| `seedance2.0-fast(满血/9图3视频3音频/5-15秒/480P/按秒)` | 5–15 秒 | 480P | 9 图、3 视频、3 音频，合计 15 | 9 + 3 + 3 满量已出片 |
| `seedance2.0-fast(9图3视频3音频/4-15秒/720P/按秒)` | 4–15 秒 | 720P | 9 图、3 音频，合计 12 | **参考视频待开放**，不要传 `videos`；参考图作场景参考，不作首帧 |
| `seedance2.0-fast(9图/5秒、10秒、15秒/720P/按次)` | 只接受 5、10、15 秒 | 720P | 只收图片，最多 9 张 | 按条计费，三个时长同价；可用 `input_reference` 传单图 |

</details>

<details>
<summary>Seedance 2.0 Mini：低成本（2 个）</summary>

| 模型 ID | 时长 | 画质 | 参考素材上限 | 说明 |
| --- | --- | --- | --- | --- |
| `seedance2.0-mini(全参/9图3视频3音频/5-12秒/480P/按秒)` | 5–12 秒 | 480P | 9 图、3 视频、3 音频，合计 15 | 最长 12 秒；参考图作首帧；接受真人照片 |
| `seedance2.0-mini(满血/9图3视频3音频/5-15秒/720P/按秒)` | 5–15 秒 | 720P | 9 图、3 视频、3 音频，合计 15 | |

</details>

<details>
<summary>Seedance 2.0 标准版（2 个）</summary>

| 模型 ID | 时长 | 画质 | 参考素材上限 | 说明 |
| --- | --- | --- | --- | --- |
| `seedance2.0(满血/9图3视频3音频/5-15秒/480P、720P/按秒)` | 5–15 秒 | 480P、720P | 9 图、3 视频、3 音频，合计 15 | |
| `seedance2.0(原生过真人/9图3视频3音频/5-15秒/480P、720P/按秒)` | 5–15 秒 | 480P、720P | 9 图、3 音频，合计 12 | **参考视频暂未开放**，不要传 `videos` |

</details>

<details>
<summary>Seedance 2.5：最长 30 秒（5 个）</summary>

| 模型 ID | 时长 | 画质 | 参考素材上限 | 说明 |
| --- | --- | --- | --- | --- |
| `seedance2.5(满血/30图10视频10音频/5-30秒/480P、720P/按秒)` | 5–30 秒 | 480P、720P | 30 图、10 视频、10 音频，合计 50 | 不填 `resolution` 时按 480P |
| `seedance2.5(满血/30图10视频10音频/5-30秒/1080P/按秒)` | 5–30 秒 | 1080P | 30 图、10 视频、10 音频，合计 50 | |
| `seedance2.5(原生过真人/30图10视频10音频/5-30秒/480P、720P/按秒)` | 5–30 秒 | 480P、720P | 30 图、10 视频、10 音频，合计 50 | |
| `seedance2.5-flash(满血/10图5视频5音频/5-30秒/480P、720P/按秒)` | 5–30 秒 | 480P、720P | 10 图、5 视频、5 音频，合计 20 | |
| `seedance2.5-pro(全参/过人脸/30图10视频10音频/4-30秒/720P/按秒)` | 4–30 秒 | 720P | 30 图、10 视频、10 音频，合计 50 | |

</details>

### Wan 3.0 {#wan}

<details>
<summary>Wan 3.0（1 个）</summary>

| 模型 ID | 时长 | 画质 | 参考素材上限 | 说明 |
| --- | --- | --- | --- | --- |
| `wan3.0(满血/10图5视频5音频/4-30秒/480P、720P/按秒)` | 4–30 秒 | 480P、720P | 10 图、5 视频、5 音频，合计 20 | 可选画幅，`9:16`、`1:1` 已实测出片；4K 参考图可用 |

</details>
