---
title: 快速开始
---

# 快速开始

UseGoodAI 接入助手适合第一次接入中转站或更换密钥。它能一次配好 Codex 对话和生图工具，也能接入 Claude 和 Antigravity，让这些软件使用中转站的模型。接入 Codex 时会自动修改 `.codex` 下的 `config.toml`、`auth.json` 并安装选中的生图工具。

<!-- 2026-12-19 文档版本 0.1.73，补充全自动接入实拍图、手动粘贴密钥及网站一键导入的操作。 -->

<a id="quick-connect-helper"></a>

<a id="_1-下载并打开助手"></a>

## 1. 下载助手

先[安装 Codex](/codex/)，保存正在进行的任务。接入时助手会关闭相关软件。

加入 QQ 群 <span style="color: #d93025;"><strong>1020015031</strong></span>，在群文件下载「中转站快速导入工具」。解压后打开对应系统的文件夹，双击 `UseGoodAI中转快速接入助手`。

<a id="mac"></a>
<a id="mac-接入"></a>

| 系统 | 首次打开遇到拦截时 |
| --- | --- |
| Windows | 点 **更多信息 → 仍要运行** |
| Apple 芯片 Mac | 点 **完成**，到 **系统设置 → 隐私与安全性** 底部点 **仍要打开**，按系统提示确认 |

Linux 和 Intel 芯片 Mac 用[终端接入](#mac-终端)。Apple 芯片 Mac 也可以使用这一入口。

<details>
<summary>不方便进群？下载工具合集</summary>

[下载中转站快速导入工具](/download/usegoodai-tools.zip)，解压后打开对应系统的文件夹。

</details>

<a id="helper-powershell"></a>

<details>
<summary>Windows 用 PowerShell 下载助手</summary>

1. 按 `Win + X` 打开 **终端** 或 **Windows PowerShell**。
2. 粘贴下面的命令，按回车。

```powershell
irm https://docs.usegoodai.com/install/helper.ps1 | iex
```

3. 助手下载到桌面并自动打开。以后双击桌面上的 `UseGoodAI中转快速接入助手` 也能打开。下载失败时，窗口里会提示去群文件下载。

</details>

<a id="_2-点「接入」"></a>
<a id="_3-一键导入"></a>
<a id="_2-选择项目并接入"></a>

## 2. 全自动接入（推荐）

打开助手，勾选需要接入的软件，然后点 **接入**。助手会根据本机安装和接入情况，自动勾选需要接入的项目。已接入的软件也可以重新勾选。

<a class="doc-image-link" href="/images/quick-start/helper-select.png" target="_blank" rel="noopener">
  <img src="/images/quick-start/helper-select.png" alt="Windows 接入助手的自动接入小窗，勾选 Codex、生图工具、Claude 和 Antigravity 后点击接入" style="max-width: 380px; width: 100%; height: auto;">
</a>

- Windows 没看到小窗时，在对应的软件页签点窗口中间的 **全自动导入**。打开的小窗会勾选当前软件，可以再勾选其他项目。
- 没安装的软件会显示 **下载**。先安装对应软件，再打开助手。生图工具由助手随接入一起安装。
- Apple 芯片 Mac 打开助手后直接显示选择窗口，支持 Codex、生图工具和 Antigravity，还可以勾选国产模型。Mac 的 Claude 请看 [Claude Desktop 接入](/claude/desktop)。

点 **接入** 后，助手会优先使用本机已有的可用密钥。需要从网站获取密钥时，会打开浏览器。登录 UseGoodAI 账号，网页提示 **继续接入** 时点一下，回到助手查看进度。网站会复用对应分组的可用密钥，缺少的才会创建。

接入完成后，每个成功的项目右侧会显示 **✓**，Codex 一行还会显示余额。小窗显示「全部接好了」时，点 **完成**。

<a class="doc-image-link" href="/images/quick-start/helper-complete.png" target="_blank" rel="noopener">
  <img src="/images/quick-start/helper-complete.png" alt="自动接入完成后的助手界面，四个项目全部接好，点击完成" style="max-width: 380px; width: 100%; height: auto;">
</a>

有项目未完成时，按红色 **×** 旁的提示处理，再勾选对应项目，点 **重试未完成项**。黄色提示表示已接入，仍有余额、额度或网络等情况需要处理。

<a id="_3-重新打开-codex-测试"></a>
<a id="_4-发送测试消息"></a>

## 3. 重新打开软件并测试

关闭助手，重新打开刚接入的软件。

- Codex：新建任务，发送 `测试`。接好了生图工具的用户，再发送 `画一张白底红苹果`。
- Claude 和 Antigravity：新开对话，发送 `测试`。通过 Antigravity CLI 使用时，关闭整个终端再重新打开。

新账号余额为 0 时，先充值，或进群私发账号邮箱给群主领 2 元。

<a id="_1-创建-api-key"></a>

## 其他接入方式

需要使用指定密钥、重新接入单个软件或更换密钥时，打开管理后台的 [API 密钥](https://www.usegoodai.com/keys) 页面。找不到对应分组的密钥时，点 **创建密钥**，名称自定，按下表选择分组。

| 要接入的软件 | 密钥分组 | 网站一键导入按钮 |
| --- | --- | --- |
| Codex | GPT 开头的编程分组 | **一键导入 Codex** |
| 生图工具 | 专门画图分组 | **一键导入生图工具** |
| Claude（Windows） | Claude 分组 | **一键导入 Claude** |
| Antigravity | Gemini 分组 | **一键导入 Antigravity** |

<details>
<summary>查看创建密钥的截图</summary>

<a class="doc-image-link" href="/images/quick-start/create-api-key-1.jpg" target="_blank" rel="noopener">
  <img src="/images/quick-start/create-api-key-1.jpg" alt="进入 API 密钥页面并点击创建密钥">
</a>

<a class="doc-image-link" href="/images/quick-start/create-api-key-2.jpg" target="_blank" rel="noopener">
  <img src="/images/quick-start/create-api-key-2.jpg" alt="填写密钥名称并选择正确分组">
</a>

<a class="doc-image-link" href="/images/画图/画图专用分组.jpg" target="_blank" rel="noopener">
  <img src="/images/画图/画图专用分组.jpg" alt="在 API 密钥列表核对专门画图分组的密钥">
</a>

</details>

<a id="manual-paste"></a>

### 手动粘贴密钥

**在自动接入小窗里粘贴（Windows 和 Apple 芯片 Mac）：**

1. 从后台复制对应分组的完整密钥。
2. 小窗正在等待网页时，先点 **取消**。然后点要接入的软件右侧的剪贴板图标，粘贴密钥。
3. 勾选对应项目，点 **接入** 或 **重试未完成项**。

**Windows 直接在单项页面粘贴：**

- 关闭小窗，切到 **Codex**、**Claude** 或 **Antigravity** 页签，在顶部的密钥输入框粘贴，点旁边的 **一键接入**。复制密钥后切回助手时，空着的输入框会尝试自动填入密钥。
- 生图工具在 **Codex → 生图工具** 页面。粘贴专门画图分组的密钥，点 **一键导入生图工具**。

接入成功后，重新打开对应的软件并按第 3 步测试。

<a id="website-import"></a>

### 从网站一键导入

1. 打开接入助手，再进入后台 **API 密钥** 页。Windows 的 Codex、Claude 和 Antigravity 页也可点密钥输入框下方的 **网站密钥页** 直接进入。生图工具未保存密钥时，点 **打开中转站 API 密钥页**。
2. 找到要使用的密钥，点击上表中对应的 **一键导入** 按钮。浏览器询问是否打开接入助手时，点 **打开**。
3. 回到助手查看结果。自动接入小窗中的成功项目会显示 **✓**，Windows 单项页面会提示导入成功。重新打开接入的软件即可测试。

全自动接入时，网页引导你到 API 密钥页逐项导入的情况，也按这里操作。

<a id="运行脚本遇到问题"></a>
<a id="_2-运行接入命令"></a>
<a id="command-line"></a>

## 遇到问题

| 提示或现象 | 怎么办 |
| --- | --- |
| 浏览器没打开 | 点小窗里的 **打开接入网页**。需要换浏览器时，点 **复制链接**。网页出现 **继续接入** 时点一下，再回到小窗 |
| 网站点 **一键导入** 没反应 | 回到助手，按[手动粘贴密钥](#manual-paste)的步骤接入 |
| 网页提示接入链接已过期 | 回小窗点 **重试未完成项** |
| 浏览器自动进了 API 密钥页 | 回小窗查看结果。已接入时可以关闭网页。还在等待逐项导入时，按[从网站一键导入](#website-import)操作 |
| 要安装 WebView2 运行库 | 点 **确定** 下载安装 |
| 助手提示电脑的日期时间不对，或 PowerShell 提示「未能为 SSL/TLS 安全通道建立信任关系」 | 右键任务栏右下角的时间，选 **调整日期和时间**，打开 **自动设置时间**，点 **立即同步**，再试一次。时间正确还报错看 [证书报错](/errors/#ssl-trust) |
| 密钥格式不对 | 回后台重新复制完整密钥（带 `****` 的是遮挡过的，不能用） |
| 密钥无效、已停用或过期 | 粘贴对应分组的有效密钥，重新接入 |
| IP 受限或额度已用完 | 已保存密钥，到网站查看这把密钥的限制 |
| 已配置，提示余额不足 | 密钥已保存，余额恢复后重新打开软件即可 |
| 已配置，提示网络异常 | 配置已保存，联网后重新打开软件 |
| 提示无法获取或创建密钥 | 有完整密钥就直接粘贴。没有密钥时联网后点 **重试未完成项** |
| 没能自动关闭 Codex | 手动退出 Codex 再打开，不行就重启电脑 |
| 发 `画一张白底红苹果` 没出图 | 完全退出 Codex 再打开，新建任务再发 |
| 其他报错 | 看 [报错与踩坑](/errors/) |

<details>
<summary>改了哪些文件</summary>

接入 Codex 会更新 `C:\Users\你的用户名\.codex\`（Mac 为 `~/.codex/`）里的两个文件。

- `config.toml` 写入本站地址和模型，替换原来的接口。保留 MCP、插件和项目信任等设置。单独重接 Codex 后，原有国产模型可[重新导入](/codex-models)。
- `auth.json` 保存 Codex 的编程密钥。

旧文件备份在同目录，文件名带 `.bak.时间戳`。生图工具的[专用密钥和安装文件](/image-video-group-image)单独保存。

</details>

<details>
<summary>改回官方账号登录</summary>

Windows 在助手的 Codex 页点 **恢复官方登录**。没有助手时，在 PowerShell 运行下面的命令。

```powershell
irm https://docs.usegoodai.com/install/codex-restore.ps1 | iex
```

Mac 在终端运行下面的命令。

```bash
curl -fsSL https://docs.usegoodai.com/install/codex-restore.sh | bash
```

恢复时会清空登录凭据和中转站的接口配置，MCP 等其它配置不动。重新打开 Codex，用官方账号登录。

</details>

<a id="mac-终端"></a>

<details>
<summary>在 macOS 或 Linux 上用终端接入</summary>

打开终端。Mac 可按 `Command + 空格` 搜索「终端」。运行下面的命令，按提示粘贴编程分组密钥。

```bash
curl -fsSL https://docs.usegoodai.com/install/codex.sh | bash
```

再运行下面的命令，按提示粘贴专门画图分组密钥。完成后重新打开 Codex，新建任务测试。

```bash
curl -fsSL https://docs.usegoodai.com/install/usegoodai-imagines-tool/install.sh | bash
```

</details>

## 接下来

- [导入国产模型](/codex-models)：把国产模型加进 Codex 的模型菜单，和 GPT 来回切换。
- [Codex 改中文版](/codex-chinese)：没有梯子时把 Codex 界面改成中文。
- [安装生图工具](/image-video-group-image)：生图的常用说法、支持的模型和 GIF 动图。
- [CC Switch 接入](/codex-cc-switch)：在官方账号和中转站之间来回切。
- [Claude Desktop 接入](/claude/desktop)：用助手一键连接 Claude 桌面版。
- [Antigravity 接入](/clients/antigravity)：用 Gemini 分组的密钥接入反重力 App 和 CLI。
- [手动配置](/codex/manual-config)：自己改配置文件。
- [模型价格](/models)
