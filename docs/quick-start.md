---
title: 快速开始
---

# 快速开始

UseGoodAI 接入助手能一次配好 Codex 对话和生图工具。它会写入 `.codex` 下的 `config.toml`、`auth.json` 并安装生图工具，不用手动改文件。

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

## 2. 选择项目并接入

在小窗勾选要接入的软件，点 **接入**。进度和结果都在小窗里。Windows 没看到小窗时，打开要接入的软件页签，点 **全自动导入**。接入完成后，点 **完成**，关闭助手并重新打开刚接入的软件。

<a id="_3-重新打开-codex-测试"></a>
<a id="_4-发送测试消息"></a>

<details>
<summary>接入完成后怎么测试</summary>

重新打开 Codex，新建任务，发送 `测试`。收到回复后，再发送 `画一张白底红苹果`。

新账号余额为 0 时，先充值，或进群私发账号邮箱给群主领 2 元。

</details>

<a id="运行脚本遇到问题"></a>
<a id="_2-运行接入命令"></a>
<a id="command-line"></a>

## 遇到问题

| 提示或现象 | 怎么办 |
| --- | --- |
| 小窗提示登录 | 在打开的网页登录 UseGoodAI，接入会自动继续。回到小窗查看结果 |
| 浏览器没打开 | 点小窗里的 **打开接入网页**。需要换浏览器时，点 **复制链接**。网页出现 **继续接入** 时点一下，再回到小窗 |
| 小窗显示有项目未完成 | 按对应行的提示处理，勾选要再试的项目，点 **重试未完成项** |
| 要用指定密钥 | 小窗还在等网页时先点 **取消**。点对应行的粘贴图标填入完整密钥，再点 **接入** 或 **重试未完成项** |
| 网站点 **一键导入** 没反应 | 回小窗点 **取消**，点对应行的粘贴图标填入完整密钥，再点 **重试未完成项** |
| 网页提示接入链接已过期 | 回小窗点 **重试未完成项** |
| 浏览器自动进了 API 密钥页，或提示回助手看结果 | 回到接入小窗看每项结果，网页可以关闭 |
| 自动接入用哪把密钥 | 网站使用当前登录账号里的对应分组密钥。有可用的就复用，没有时才创建 |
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

<a id="_1-创建-api-key"></a>

<details>
<summary>在 API 密钥页逐项导入</summary>

小窗提示在旧版 API 密钥页逐项导入时，到网页对应行点下表的按钮。没有对应密钥，先点 **创建密钥**，名称自定，分组按表选。

| 小窗里的项目 | 网站分组 | 点这个按钮 |
| --- | --- | --- |
| Codex | GPT 开头的编程分组 | **一键导入 Codex** |
| 生图工具 | 专门画图分组 | **一键导入生图工具** |

浏览器询问是否打开助手时点 **打开**。回到小窗查看结果，完成的行会显示 **✓**。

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

</details>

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
