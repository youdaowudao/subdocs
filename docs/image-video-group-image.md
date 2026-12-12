---
title: 安装生图工具
---

# 安装生图工具

生图工具适合在 Codex 中直接制作图片、修改产品图或生成 GIF 动图：说出要求后，结果直接显示在对话中。它还支持视频生成和编辑、Grok Imagine Image 2.0、Nano Banana 3 及可选音色和格式的旁白音频；参考视频按秒收费的型号需要 V0.10.12 或更新版本。安装器自动写入 Codex 的工具目录、Skill、生图规则和放行规则，生图时不弹权限申请，无需手工改配置；先完成 [快速开始](/quick-start)。

<!-- 2026-12-12 文档版本 0.1.58，适配生图工具 V0.10.13。 -->

## 1. 创建专门画图分组的 API Key

在管理后台 **API 密钥** 页面另建一个 Key，名称写“画图专用”，分组选 **专门画图分组**，创建后复制。这把 Key 共用于生图、视频和旁白，不是 Codex 对话用的 Key，两个不要复制反。

<details>
<summary>查看分组截图</summary>

<a class="doc-image-link" href="/images/画图/画图专用分组.jpg" target="_blank" rel="noopener">
  <img src="/images/画图/画图专用分组.jpg" alt="在 API 密钥页面核对专门画图分组并复制画图专用 API Key">
</a>

</details>

## 2. 安装生图工具

用接入助手的，按 [快速开始 → 一键导入](/quick-start#_3-一键导入) 点画图那把密钥的「一键导入」即可，不用运行下面的命令。

Windows 按 `Win + X`，点击 **终端** 或 **Windows PowerShell**；Mac 和 Linux 打开 **终端**。粘贴对应命令运行：

::: code-group

```powershell [Windows]
irm https://docs.usegoodai.com/install/usegoodai-imagines-tool/install.ps1 | iex
```

```bash [Mac / Linux]
curl -fsSL https://docs.usegoodai.com/install/usegoodai-imagines-tool/install.sh | bash
```

:::

首次安装看到“请输入专门画图分组 Key”时，粘贴第 1 步复制的 Key，按回车。没有 Key 时直接回车，先装好工具，之后再补；不会反复要求输入。支持 x64 Windows、x64 Linux 和 Mac（Apple 芯片和 Intel 芯片）。

<details>
<summary>不想用 PowerShell？</summary>

直接[下载工具合集 ZIP](/download/usegoodai-tools.zip)，解压后按系统打开。Windows 只有一个 `1.UseGoodAI中转快速接入助手.exe`，在助手下方点**生图工具**，再点**打开中转站 API 密钥页**，选画图分组的密钥点**一键导入**。Mac 先双击打开一次 `1.UseGoodAI中转快速接入助手.app`，再双击 `2.UseGoodAI生图工具.app`，装好后保持窗口打开，到网站选**专门画图分组**的密钥点「一键导入」，或把 Key 粘贴进窗口。

</details>

## 3. 打开 Codex 开始生图

完全退出 Codex 再重新打开（放行规则在启动时加载），新建任务，发送 `画一张白底红苹果`。图片会直接显示在对话中。

生成动图时发送 `画一个红色立方体旋转的循环 GIF 动图`。默认使用 2.6 Flare 和自动尺寸；指定 `用 gpt-image-2.6-sunburst` 可换 Sunburst。当前接口不能保证精确帧数、时长或固定像素，工具会报告文件的实际动画信息，详细参数见 [GIF 动图](/images/params#gif)。

### 用 Nano Banana 3 修改图片

使用 V0.10.13 或更新版本。把图片拖进 Codex，按下面的例子说出要改什么、保留什么。

| 任务 | 发给 Codex 的说法 |
| --- | --- |
| 局部换色 | 用 Nano Banana 3 只把红杯换成蓝色，保留卡片、柠檬和构图。 |
| 接着改字 | 在刚才的蓝杯图上，把卡片上的 LIME 27 改为 LIME 42，保留原字体和位置。 |
| 两图合成 | 用 Nano Banana 3 把图一的红杯和图二的蓝杯放在同一张桌上，横图 16:9。 |
| 透明抠图 | 抠出红杯，杯柄内孔也要透明，保存为透明背景 PNG。 |

工具支持 1K 档，默认方图，还可选 16:9、9:16、3:4。局部修改会尽量保留原画面，无法保证其他区域的每个像素都不变。抠图需要先提供原图。需要换成白底时直接说“换成白底”。

### 生成视频和文字旁白

使用 V0.10.11 或更新版本，在 Codex 的新任务中直接说：

| 要完成的任务 | 发给 Codex 的说法 |
| --- | --- |
| 生成 MP4 视频 | `生成一段 10 秒的短片：海边日出，镜头缓慢推进。` |
| 给短片生成旁白 | `把这段文字生成旁白并保存为 MP3：欢迎来到今天的展览。` |
| 选择旁白音色和格式（V0.10.11） | `用温暖女声朗读这段文字，保存为 WAV：欢迎来到今天的展览。` |

不用另装工具或再建 Key，也不用手动运行命令。视频模型、规格和售价看 [视频生成](/video)，旁白看 [文字转语音](/video#speech)。旁白默认保存在当前项目的 `audio` 目录，没有项目时保存在桌面的 `audio` 目录。

使用参考视频按秒收费的模型时，先升级到 V0.10.12 或更新版本。Codex 可读取主站参考秒价、最高冻结和最终费用，不需要自己测量参考视频时长。

<details>
<summary>查看常用说法</summary>

```text
画一张雨后城市街道的人物照片，电影感，自然光影，不要文字和水印。
```

```text
参考当前文件夹里的产品照片，生成一张白底电商主图。
```

```text
把这张图片的背景改成浅灰色，保留主体不变。
```

```text
用 nano-banana-2 按同一个要求生成 3 张图片。
```

</details>

<details>
<summary>查看支持的模型</summary>

| 模型 | 什么时候用 |
| --- | --- |
| `gpt-image-2.6-flare` | 默认模型，普通生图、修图和批量，输出 2K |
| `gpt-image-2.6-sunburst` | 说“高清”“精修”“重要成品”时自动使用，输出 2K |
| `gpt-image-2.5-flare`、`gpt-image-2.5-sunburst` | 上一代静态图模型，明确指定时使用 |
| `gpt-image-2` | 指定时使用 |
| `gpt-image-1k-th` | 低成本 1K 方图，适合草图 |
| `grok-imagine-image-2.0` | 创意出图、参考图与修图；文生图支持 1K、2K、4K，修图不指定尺寸 |
| `nano-banana-2`、`nano-banana-2.1` | 需要特殊比例，例如 4:1、1:8 |
| `nano-banana-3` | 局部改色、替换文字、双图参考和透明抠图（V0.10.13 起） |
| `nano-banana-pro` | 复杂画面和细节，当前只输出 1024x1024 |

用其它模型时，在说法里写模型名。尺寸和参数看 [生图参数汇总](/images/params)，价格看 [模型价格](/models)。

</details>

<details>
<summary>更新、卸载和文件位置</summary>

更新：对 Codex 说“更新生图工具”，Codex 会自己完成更新，沿用已保存的专门画图 Key；不需要输入新 Key。也可重新运行第 2 步安装命令，自动显示已安装版本并保留 Key。缺少 Key 也能先升级程序。Windows 助手打开「生图工具」，显示旧版本时点一键更新按钮；Mac 重新下载最新合集后运行第二个 App。完成后完全退出并重新打开 Codex，新建任务。确认需要按参考视频秒收费时，使用 V0.10.12 或更新版本。

卸载：对 Codex 说“卸载中转站生图工具”。专门画图 Key 默认保留，永久删除前会单独确认。

生成的图片保存在当前项目的 `images` 文件夹；没有打开项目时保存在桌面的 `images` 文件夹。

安装器写入这四处（Windows 在 `C:\Users\你的用户名\.codex\`，Mac 和 Linux 在 `~/.codex/`）：

| 位置 | 内容 |
| --- | --- |
| `tools/usegoodai-imagines-tool/` | 工具程序和专门画图 Key |
| `skills/usegoodai-image-video/` | 新版生图、视频与旁白 Skill |
| `AGENTS.md` | 追加生图规则，不改动原有内容 |
| `rules/usegoodai-imagines-tool.rules` | 放行规则：生图工具的命令直接运行，不弹权限申请 |

</details>

## 安装或生图失败

| 遇到的问题 | 处理方法 |
| --- | --- |
| 安装器提示 Key 无效，或生图返回鉴权错误 | 在 Windows 助手或 Mac 第二个 App 里重新导入画图 Key；终端用户打开下方“终端更换画图 Key” |
| 刚安装或更新后，生图时弹出权限申请 | 完全退出 Codex 再重新打开，新建任务后再试 |
| 提示连不上 api.usegoodai.com | 按提示处理，不用重启 Codex：开着 VPN 时，在 VPN 软件里打开「系统代理」或「TUN / 增强模式」（不支持 PAC 自动代理）；提示 VPN 没有响应时，先打开 VPN 软件；没开 VPN 时检查网络 |
| Codex 只回复图片路径，没有显示图片 | 对 Codex 说“把图片直接显示在对话里” |
| 生图接口返回错误 | 工具不会自动重试或换模型，稍后重新发一次 |
| 图片无法保存 | 在 Codex 里打开一个有写入权限的项目文件夹后再试 |

<details>
<summary>终端更换画图 Key</summary>

已安装工具后，在对应终端运行下面的命令，再粘贴新的画图 Key，按回车。此入口明确更换密钥，保留工具和 Codex 配置。

::: code-group

```powershell [Windows]
$imageHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
& (Join-Path $imageHome 'tools\usegoodai-imagines-tool\usegoodai-imagines-tool.exe') install --key-stdin
```

```bash [Mac / Linux]
"${CODEX_HOME:-$HOME/.codex}/tools/usegoodai-imagines-tool/usegoodai-imagines-tool" install --key-stdin
```

:::

</details>

<details>
<summary>不用一键安装：让 Codex 创建 Python 脚本</summary>

脚本和规则只放在当前项目，只对当前项目生效，不安装全局 Skill。把下面整段发给 Codex：

```text
请完整阅读下面两个页面，严格按照操作：
https://docs.usegoodai.com/image-video-group-image.html （“自建脚本规则”）
https://docs.usegoodai.com/images/params.html （各模型接口和参数）

完成以下任务：
1. 在当前文件夹创建一个可运行的单文件生图脚本，文件名为“生成图片.py”。
2. 创建或更新当前项目根目录的 AGENTS.md，保留原有内容，写入“自建脚本规则”中的“项目生图规则”。
3. 除“生成图片.py”和 AGENTS.md 外，不创建其它文件，不自动安装依赖。
4. 为 UseGoodAI API Key 保留一个明显的配置项，创建完成后只让我填写这个值。
5. 脚本由 Codex 调用，每次接收完整图片描述、模型、数量、规格和可选原图文件，不把图片描述写死。
6. 模型选择顺序固定为：用户明确指定模型时使用该模型；未指定模型且明确要求高清、高质量、精细细节、精修、严格保留原图或重要成品时使用 gpt-image-2.6-sunburst；其余未指定模型的任务默认使用 gpt-image-2.6-flare。
7. 多图按张拆成独立的单张请求，每张只发送一次，禁止自动重试或静默更换模型。
   GIF 使用两个 2.6 模型，按生图参数汇总的 GIF 请求体发送；默认 output_format=gif、size=auto、quality=low、n=1，不接参考图。帧数与时长不能保证精确生效，以解码后的文件为准。
8. 成功后最终回复用绝对路径 Markdown 图片语法嵌入每张图片，例如 `![生成结果](/absolute/path/image.png)`，不得只回复文件路径或普通链接。失败时显示脱敏错误，不创建空图片。
```

以后在这个项目里直接对 Codex 说“画一张……”即可。

#### 自建脚本规则

1. API Key 填 **专门画图分组** 的 Key。不读取或覆盖 Codex 的 `auth.json`，Key 不写进记录、错误信息或图片目录。
2. 接口、参数和返回图片的读取方法按 [生图参数汇总](/images/params)。
3. 图片保存到当前项目的 `images` 文件夹；没有项目时保存到桌面的 `images` 文件夹。只保留最终图片，不保存请求、响应或摘要文件。
4. 单图向 Codex 返回 `output_file`，多图返回 `output_files`。
5. HTTP 非 2xx、解码失败或保存失败时立即停止，不自动重试、不换模型。

项目生图规则（写入当前项目 `AGENTS.md`）：固定使用本项目的 `生成图片.py`；模型只能从生图参数汇总里选择；每次调用前说明使用的模型；不读取或显示 Key；失败不重试；成功后直接用绝对路径 Markdown 图片语法嵌入所有成功图片，不再调用 `view_image` 重新读取。

</details>
