<!-- 2026-12-01 文档版本 0.1.49。 -->

# 使用 Seedance 生成视频

Seedance 可以根据文字描述和参考素材生成 MP4 视频，适合制作短片、批量出片，或把视频生成接到自己的程序里。用「专门画图分组」的 API Key 提交任务，查到完成后下载。

让 AI 接入时，在当前目录生成 `生成视频.py`。手动调用可直接复制下方命令。查询画质、时长、参考素材和价格时，打开 [模型价格](/models) 的「视频」分类。

## 懒人方法：让 AI 写一个视频脚本

把下面这段发给能操作本机文件的 AI：

```text
请帮我写一个调用 UseGoodAI 视频接口的可运行脚本，文件名叫「生成视频.py」。只写一个脚本，不额外安装依赖。

1. 从环境变量 USEGOODAI_API_KEY 读取 API Key，请求头为 Authorization: Bearer <API Key>。不要把 Key 写进脚本、日志或输出。
2. 通过 GET https://api.usegoodai.com/v1/models 获取当前 Key 可用的模型名，按用户指定的模型原样填写。模型的画质、时长和素材上限查 https://docs.usegoodai.com/models。
3. 提交 POST https://api.usegoodai.com/v1/videos，请求头 Content-Type: application/json。最小请求体示例：{"model":"seedance2.0-fast(满血/9图3视频3音频/5-15秒/480P/按秒)","prompt":"秋日森林中的溪流","seconds":"6","resolution":"480p","aspect_ratio":"16:9"}。若用户提供参考素材，按模型规格附加 images、videos、audios 三个公网链接数组，不自动上传文件或增加素材。
4. 保存提交响应里的 id（视频任务号）。GET https://api.usegoodai.com/v1/videos/{id} 查询任务，约每 10 秒查一次。completed 后用同一任务号 GET https://api.usegoodai.com/v1/videos/{id}/content 下载 MP4 到当前目录的 videos 文件夹。
5. 显示真实 progress。failed 时显示 error.message。查询、下载断线只恢复原任务，等待超时仍保存任务号，不重新提交生成。
6. 提供按原任务号继续查询的方式，以及 GET https://api.usegoodai.com/v1/videos?limit=20 查找当前 Key 的任务。提交响应丢失时由用户确认原任务号，脚本不自动重发。
7. 显示 HTTP 状态、失败信息和响应头 X-Request-ID。下载只保存有效的 MP4，再告诉我成片路径。
```

## 选择模型和画质

打开 [模型价格](/models)，切换到视频分类，复制所需模型的完整 ID。不同模型有各自的画质、输出时长、价格和参考素材上限。

- 需要快速出片，可选择 Seedance 2.0 Fast；需要低成本预览，可选择 Mini。
- Seedance 2.5、Wan 3.0 有最长 30 秒的型号，画质按价格页选择。
- Fast 720P 有按秒和按条两个型号。按条型号只接受 5、10、15 秒。

`resolution` 表示清晰度档位，例如 `480p`、`720p`、`1080p`；`seconds` 表示请求的视频时长。画面比例和实际文件像素由模型决定。例如 480P 横屏成片不一定是同一个像素尺寸，6 秒请求的实际成片可能为 6.08 秒。

## 参考图片、视频和音频怎么传 {#reference-materials}

参考素材使用三组 URL 数组。

| 字段 | 用途 |
| --- | --- |
| `images` | 参考图片链接数组，例如一张图、人物或场景参考 |
| `input_reference` | 单张参考图链接，填一个字符串。与 `images` 二选一 |
| `videos` | 参考视频链接数组，例如动作、运镜参考 |
| `audios` | 参考音频链接数组，例如声音或节奏参考 |
| `first_frame`、`last_frame` | 首尾帧字段，本页型号暂未开放 |

纯文字生成时省略素材字段。传素材时填写生成期间可直接访问的 HTTP/HTTPS 文件链接。带参考音频时同时提供该型号允许的图片或视频。

**每种素材的份数和所有素材的总份数，都要符合所选型号的规格。** 从价格页读取当前上限，型号名称里的数量用来识别型号。

| 型号或素材类型 | 合计限制 |
| --- | --- |
| Fast 720P（按秒） | 最多 9 图、3 音频，合计最多 **12 份**。**参考视频待开放** |
| 满血 Fast 480P（按秒） | 合计最多 **15 份**。9 图 + 3 视频 + 3 音频已出片 |
| 其它 9 图 / 3 视频 / 3 音频型号 | 查所选型号的价格页规格。满量组合尚未验证 |
| 10 图 / 5 视频 / 5 音频、30 图 / 10 视频 / 10 音频型号 | 主站分别配置合计 20、50 份。满量组合尚未验证 |
| Seedance 2.0 原生过真人 | 可传图片和音频，参考视频暂未开放 |
| Fast 720P（按条） | 只接受参考图片，最多 9 张 |

带参考视频时按所选型号的限制调整素材。遇到时长拒绝提示时，缩短参考片段后再提交。

## 提交一个视频任务

| JSON 字段 | 填写方法 |
| --- | --- |
| `model` | 必填，复制价格页上的完整模型 ID |
| `prompt` | 必填，写要生成的画面和动作 |
| `seconds` | 输出秒数，填正整数或整数字符串，如 `6` 或 `"6"`。时长档按型号选 |
| `resolution` | 清晰度，如 `480p`、`720p` 或 `1080p`。按型号所列档位填写 |
| `aspect_ratio` | 画面比例，如 `16:9`、`9:16` 或 `1:1`。按型号支持情况填写 |
| `n` | 可省略，填写时只接受整数 `1` |

在本机环境变量中设置 `USEGOODAI_API_KEY`。复制下面的命令即可提交一条满血 Fast 480P、6 秒的纯文字生成任务。需要参考素材时，按[参考素材的填写方式](#reference-materials)添加链接。

```bash
curl -sS https://api.usegoodai.com/v1/videos \
  -H "Authorization: Bearer $USEGOODAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"seedance2.0-fast(满血/9图3视频3音频/5-15秒/480P/按秒)","prompt":"一段秋日森林溪流短片，镜头缓慢移动","seconds":"6","resolution":"480p","aspect_ratio":"16:9"}'
```

每次提交只生成一条视频。不传 Sora 的 `size`、其它平台的 `duration` 等字段。一条任务受理后会返回类似：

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
  "error": null
}
```

保存响应里的 `id`，即**视频任务号**，查询和下载都填这个号码。找客服排查请求时，另提供出错那次响应头里的 `X-Request-ID`。用 curl 查询时可加 `-i` 查看响应头。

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
| `failed` | 已失败，冻结金额已退回。原因见 `error.message` |

生成需要数分钟，排队繁忙时更久。每约 10 秒查询一次，按 `status` 判断任务是否完成，即使查询返回 HTTP 200。进度停留或查询超时，保存任务号，稍后查原任务。

## 下载成片

`status` 为 `completed` 后使用**同一把 Key、原来的任务号**：

```bash
curl --fail -sS https://api.usegoodai.com/v1/videos/任务号/content \
  -H "Authorization: Bearer $USEGOODAI_API_KEY" \
  -o 视频.mp4
```

下载中断时，用原任务号重新下载或用单段 Range 续传。完成后尽快保存到本机，有保留期的成片可在「我的视频」查看到期时间。

## 找回已有的视频

登录主站 [我的视频](https://api.usegoodai.com/my-videos)，切换到全部历史，按任务号查找。可以查看进度、费用、失败说明，并下载可用成片。

程序也能用提交时的 Key 查询该 Key 自己的任务列表：

```bash
curl -sS 'https://api.usegoodai.com/v1/videos?limit=20' \
  -H "Authorization: Bearer $USEGOODAI_API_KEY"
```

在返回的 `data` 里查找原任务的 `id`。当 `has_more` 为 true，用上一页的 `last_id` 作为下一页的 `after` 参数。网页可查看本人不同 Key 的任务，API 列表只显示当前 Key 的任务。

提交后网络中断、还没拿到任务号时，不要立即重发订单。先查看列表和使用记录；仍无法确认，联系支持并提供提交时间、模型名、可取得的 HTTP 请求号。

## 怎么扣费

- 按秒型号：按请求的输出秒数和对应档位的每秒价计算。例如满血 Fast 480P 当前 0.30 元/秒，6 秒为 1.80 元（分组倍率 1）。
- 按条型号：每条固定价。例如按条 Fast 720P 的 5、10、15 秒，当前价卡均为 3.90 元/条（分组倍率 1）。
- 参考素材：本页已开放参考视频的型号当前按同一输出单价计费。带参考视频时，按所选型号的价卡核对费用。

提交前被规格校验拒绝，未创建任务、未扣费。受理时先冻结金额，成功后结算，确认失败退回原冻结金额。到「我的视频」或使用记录核对实际费用。

## 遇到错误怎么查

| 现象 | 检查 |
| --- | --- |
| 提示模型或画质、时长不支持 | 从价格页重新复制模型 ID，并核对画质和秒数 |
| 提示素材数量、时长或链接错误 | 按该型号规格调整数量、时长和直链。Fast 720P（按秒）暂时去掉 `videos` 字段 |
| 查询返回 `failed` | 看 `error.message`，到我的视频/使用记录核对退款；不要自动重试 |
| 提交后连接中断或超时 | 先查已有任务，不能确定是否受理时不要再提交 |
| 下载返回 409 | 等任务 `status` 变成 `completed` 再下载 |
| 查询或下载返回 404 | 核对原任务号和提交时的同一把 Key |
| 下载返回 410 | 该成片保留期已过，查看本地已下载文件 |
| 下载返回 429 | 稍后再下载同一任务 |

联系支持时提供视频任务号、发生时间和出错那次的 `X-Request-ID`。请保管好 API Key。
