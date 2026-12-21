---
title: 安装生图工具
---

# 安装生图工具

生图工具让你在 Codex 对话里画图、修改产品图和制作 GIF，还能生成视频与旁白。已通过 [快速开始](/quick-start) 接好了生图工具，可直接打开 Codex 生图。安装器会写入 Codex 的工具目录、Skill、`AGENTS.md` 和命令放行规则，无须手动编辑文件。

<!-- 2026-12-20 文档版本 0.1.76，增加 Muse Image 2.0 与 Muse Video 2.0。 -->

<a id="_2-安装生图工具"></a>

## 1. 安装生图工具

Windows 和 Apple 芯片 Mac 打开[接入助手](/quick-start#quick-connect-helper)，勾选 **生图工具**，点 **接入**。小窗的 **生图工具** 一行会显示接入结果。

<a id="_1-创建专门画图分组的-api-key"></a>

<details>
<summary>准备画图密钥并用终端安装</summary>

Linux、Intel 芯片 Mac 和用终端安装的用户，在管理后台的 **API 密钥** 页复制 **专门画图分组** 的密钥。没有这组密钥时点 **创建密钥**，选择 **专门画图分组**。生图、视频和旁白共用这把密钥。要在接入助手里用指定密钥，点生图工具右侧的粘贴图标填写。

<a class="doc-image-link" href="/images/画图/画图专用分组.jpg" target="_blank" rel="noopener">
  <img src="/images/画图/画图专用分组.jpg" alt="在 API 密钥页面核对专门画图分组并复制画图专用 API Key">
</a>

Windows 按 `Win + X`，点击 **终端** 或 **Windows PowerShell**；Mac 和 Linux 打开 **终端**。粘贴对应命令运行：

::: code-group

```powershell [Windows]
irm https://docs.usegoodai.com/install/usegoodai-imagines-tool/install.ps1 | iex
```

```bash [Mac / Linux]
curl -fsSL https://docs.usegoodai.com/install/usegoodai-imagines-tool/install.sh | bash
```

:::

首次安装看到“请输入专门画图分组 Key”时，粘贴刚复制的密钥，按回车。没有 Key 时直接回车，先装好工具，之后再补；不会反复要求输入。支持 x64 Windows、x64 Linux 和 Mac（Apple 芯片和 Intel 芯片）。

</details>

<a id="_3-打开-codex-开始生图"></a>

## 2. 打开 Codex 开始生图

完全退出 Codex 再重新打开（放行规则在启动时加载），新建任务，发送 `画一张白底红苹果`。图片会直接显示在对话中。

制作动图时，发送 `画一个红色立方体旋转的循环 GIF 动图`。默认使用 2.6 Flare 和自动尺寸。帧数和时长的写法见 [GIF 动图](/images/params#gif)。

### 用 Nano Banana 3 画图和改图

使用 V0.12.0 或更新版本。已安装旧版的用户，先对 Codex 说「更新生图工具」，保留原来的画图 Key，更新后重开 Codex。Nano Banana 2、2.1、3 和 Pro 使用 Gemini 原生异步：任务受理后由工具自动等待并下载，不需要手动查询。

改图时告诉 Codex 原图的本机路径和要保留的内容。多张参考图按用途依次说明，工具直接读取本机文件。

| 任务 | 发给 Codex 的说法 |
| --- | --- |
| 局部换色 | 用 Nano Banana 3 只把红杯换成蓝色，保留卡片、柠檬和构图。 |
| 接着改字 | 在刚才的蓝杯图上，把卡片上的 LIME 27 改为 LIME 42，保留原字体和位置。 |
| 三张参考图 | 用 Nano Banana 3，图一的杯子放在图二的桌上，背景参考图三，横图 4:3。 |
| 从原图抠图 | 抠出红杯，杯柄内孔也要透明，保存为透明背景 PNG。 |
| 从文字画贴纸 | 用 Nano Banana 3 画一张透明底的红苹果贴纸，保存为 PNG。 |
| 画 8K 横图 | 用 Nano Banana 3 画一张白底玻璃杯产品图，8K，16:9。 |
| 按蒙版修改 | 用 Nano Banana 3，按 `底图.png` 和 `蒙版.png` 编辑，只把蒙版选中的区域改成蓝色。 |
| 生成分层 SVG | 用 Nano Banana 3 生成一张分层 SVG，左右各放一个红色圆形。把左边圆形的 `<circle>` 元素 ID 设为 `dot-a18m`，右边设为 `dot-b28n`。保存 SVG 原件。 |
| 放大已有图片 | 用 Nano Banana 3 把 `原图.png` 单独放大到 8K，不重新生图。 |
| 中断后取回 | 刚才那张图还没取回，按原任务号继续等，保存原件。 |

Nano Banana 3 默认请求 1K 方图；要 2K、4K、8K 或其他比例，直接写在要求里。8K 生图和放大已有图片是两种操作：放大时提供一张原图；蒙版编辑提供一张底图和一张蒙版。蒙版、SVG 和放大的结果以上游实际返回为准，不能保证选区外像素不变或无损放大。自己写程序时看 [原生异步的请求参数](/images/params#nano-banana-async)。

从生图工具 V0.14.0 起，Codex 会根据你的高级绘图要求自动声明对应能力。例如，要求精确修改 SVG 源码、把图片转成带指定 ID 的 SVG，或拆分成多张独立 PNG 图层，直接在 Codex 对话中描述即可。普通生图照常使用；直接调用工具时可按需传 `--capability 'svg_xml_edit'` 等参数，自己写程序时参照[可选能力声明](/images/params#nano-banana-capabilities)。已有安装可以对 Codex 说“更新生图工具”。

要在程序里用 ID 找到 SVG 元素，下载原件后核对 `id` 是否逐字匹配。图层、文字和图片元素的写法见 [生成分层 SVG 并指定元素 ID](/images/params#nano-banana-svg-ids)。

### 用 Muse Image 2.0 画图和改图

使用 V0.13.0 或更新版本。新建任务时直接指定模型，并按需要提供参考图和画幅。

```text
用 Muse Image 2.0 画一张清晨的海边书店，横图 16:9。
```

```text
用 Muse Image 2.0，图一的杯子放到图二的桌上，保留杯子的图案。
```

未指定尺寸时由模型决定。指定比例时可直接请求 16:9 或其他支持的画幅。任务受理后工具自动等待并下载原件。

### 一次画多张

发送 `画 3 张不同构图的海报，主题是清晨的海边书店`。每张单独提交，工具收到后逐张保存。每次最多 10 笔，超过时先确认总数和分批方式。对话里展示每笔已保存的主图，同一笔的额外图片另列文件链接。某一笔失败时，其他已保存的图片仍会显示。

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
| `gpt-image-2.6-flare` | 默认模型，普通生图、修图和批量，默认请求 2K |
| `gpt-image-2.6-sunburst` | 说“高清”“精修”“重要成品”时自动使用，默认请求 2K |
| `gpt-image-2.5-flare`、`gpt-image-2.5-sunburst` | 上一代静态图模型，明确指定时使用 |
| `gpt-image-2` | 指定时使用 |
| `gpt-image-1k-th` | 低成本 1K 方图，适合草图 |
| `grok-imagine-image-2.0` | 创意出图和参考图，修图时只传你指定的规格 |
| `muse-image-2.0` | 文生图、多张参考图编辑，支持自动尺寸和指定画幅 |
| `nano-banana-2`、`nano-banana-2.1` | 需要特殊比例，例如 4:1、1:8 |
| `nano-banana-3` | 局部改色、替换文字、多图参考和透明底图片 |
| `nano-banana-pro` | 复杂画面和细节 |

点名同系列的新型号时，工具按相近型号的请求格式发送原型号。能否使用由画图 Key 所属分组和上游决定。陌生品牌暂未接入，Codex 不会试发。尺寸和参数看 [生图参数汇总](/images/params)，价格看 [模型价格](/models)。

</details>

<details>
<summary>更新、卸载和文件位置</summary>

对 Codex 说“更新生图工具”。更新时沿用原来的画图密钥，缺少密钥也能先更新。

用接入助手更新时，Windows 打开 **生图工具** 页，Apple 芯片 Mac 点 **生图工具** 右侧的 **更新**。更新后在 Codex 新建任务。

更新后完全退出 Codex，重新打开并新建任务。按参考视频秒数收费的型号需要 V0.10.12 或更新版本。

要卸载时，对 Codex 说“卸载中转站生图工具”。画图密钥默认保留，永久删除前会单独确认。

生成的图片默认保存在当前项目的 `images` 文件夹。没有打开项目时，保存在桌面的 `images` 文件夹。改图会另存，遇到重名自动加编号。

安装器写入这四处（Windows 在 `C:\Users\你的用户名\.codex\`，Mac 和 Linux 在 `~/.codex/`）：

| 位置 | 内容 |
| --- | --- |
| `tools/usegoodai-imagines-tool/` | 工具程序和专门画图 Key |
| `skills/usegoodai-image-video/` | 新版生图、视频与旁白 Skill |
| `AGENTS.md` | 追加生图规则，不改动原有内容 |
| `rules/usegoodai-imagines-tool.rules` | 放行规则：生图工具的命令直接运行，不弹权限申请 |

</details>

## 安装或生图失败

生图仍在处理时，等原任务完成。对话中断或下载失败时，对 Codex 说 `按原任务号找回刚才的图，不要重新生成`。有任务号或调用编号时一并发给 Codex。新版 GPT Image、Grok 和 Nano Banana 都能在原件有效期内继续取图，找回不会新建生图订单。

| 遇到的问题 | 处理方法 |
| --- | --- |
| 安装器提示 Key 无效，或生图返回鉴权错误 | 在助手中勾选 **生图工具**，粘贴新的画图密钥，再点 **接入**。终端用户打开下方“终端更换画图 Key” |
| 刚安装或更新后，生图时弹出权限申请 | 完全退出 Codex 再重新打开，新建任务后再试 |
| 提示连不上 api.usegoodai.com | 按提示处理，不用重启 Codex：开着 VPN 时，在 VPN 软件里打开「系统代理」或「TUN / 增强模式」（不支持 PAC 自动代理）；提示 VPN 没有响应时，先打开 VPN 软件；没开 VPN 时检查网络 |
| Codex 只回复图片路径，没有显示图片 | 对 Codex 说“把图片直接显示在对话里” |
| 提示请求未发出 | 按提示检查参数、原图路径或文件夹写入权限。工具不会自动补单 |
| 接口拒绝请求 | 查看该笔的错误原因，核对模型、参数或 Key 分组，工具不会换模型再发 |
| 超时、状态未确认，或只收到部分图片 | 保留已收到的图片和编号，先找回原任务。没有结果时也不要直接重发，避免重复付费 |
| 已取回但未保存 | 按提示检查磁盘空间和文件夹权限。保留原任务号和已保存的文件，不把未保存的图片算作已交付 |
| 提示需要原稿文件 | 把完整原文保存为 UTF-8 文本文件，把路径发给 Codex。多行原稿和 Windows 下含 “ ”、—— 的文字需要这样传，工具不改写标点 |
| 安装时提示生图 Skill 已修改 | 用文件管理器把提示中的文件夹移出 `skills` 目录并备份，再让 Codex 更新 |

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
3. 编写脚本时只创建“生成图片.py”和 AGENTS.md，不自动安装依赖。
4. 运行时从项目外的私有配置文件读取 UseGoodAI API Key，完成后告诉我文件位置。不要把密钥放进脚本、命令或对话。
5. 脚本由 Codex 调用，接收图片描述、模型、数量、规格和可选参考图、蒙版或专项操作，不把图片描述写死。独立放大只接收一张原图，不需要图片描述。
6. 模型选择顺序固定为：用户明确指定模型时使用该模型；未指定模型且明确要求高清、高质量、精细细节、精修、严格保留原图或重要成品时使用 gpt-image-2.6-sunburst；其余未指定模型的任务默认使用 gpt-image-2.6-flare。
7. 多图按张拆成独立的单张请求，每张只发送一次，禁止自动重试或静默更换模型。
   Nano Banana 用原生异步接口，收到 202 后保存 task_id，后续用原 Key 查同一任务；断线用原号找回，不重发。GIF 使用两个 2.6 模型，按生图参数汇总的 GIF 请求体发送，默认 output_format=gif、size=auto、quality=low、n=1，不接参考图。
8. 每笔收到有效图片后立即保存全部原件。最终回复用绝对路径 Markdown 图片语法嵌入每笔的第一张位图，例如 `![生成结果](/absolute/path/image.png)`。SVG 原件和额外图片逐一列出文件链接。逐笔说明脱敏后的错误，不创建空图片。
```

以后在这个项目里直接对 Codex 说“画一张……”即可。

#### 自建脚本规则

1. 项目外的私有配置文件使用 **专门画图分组** 的 Key。不读取或覆盖 Codex 的 `auth.json`，Key 不写进记录、错误信息或图片目录。
2. 接口、参数和返回图片的读取方法按 [生图参数汇总](/images/params)。
3. 图片保存到当前项目的 `images` 文件夹；没有项目时保存到桌面的 `images` 文件夹。异步任务只另留找回所需的任务号和已保存路径，不保存 Key、完整请求、响应或下载临时链接。
4. 单图向 Codex 返回 `output_file`，多图返回 `output_files`。
5. HTTP 非 2xx、解码失败或保存失败时保留其他已取得的有效图片，不自动重试、不换模型。

项目生图规则（写入当前项目 `AGENTS.md`）：固定使用本项目的 `生成图片.py`；按生图参数汇总选择接口，调用前说明使用的模型。只传本机原图路径，不读取或显示 Key。失败不重试，直接展示每笔主图、额外文件链接和错误，不再调用 `view_image` 重新读取。

</details>
