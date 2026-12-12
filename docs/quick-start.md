---
title: 快速开始
---

# 快速开始

UseGoodAI 接入助手能一次配好 Codex 对话和生图工具。它会写入 `.codex` 下的 `config.toml`、`auth.json` 并安装生图工具，不用手动改文件。

<a id="quick-connect-helper"></a>

## 1. 下载并打开助手

先[安装 Codex](/codex/)，保存正在进行的任务。接入时助手会关闭相关软件。

[下载中转站快速导入工具](/download/usegoodai-tools.zip)，解压后打开对应文件夹，双击 `1.UseGoodAI中转快速接入助手`。

<a id="mac"></a>
<a id="mac-接入"></a>

| 系统 | 首次打开遇到拦截时 |
| --- | --- |
| Windows | 点 **更多信息 → 仍要运行** |
| Apple 芯片 Mac | 点 **完成**，到 **系统设置 → 隐私与安全性** 底部点 **仍要打开**，按系统提示确认 |

QQ 群 <span style="color: #d93025;"><strong>1020015031</strong></span> 的群文件也有工具合集。新人进群私发账号邮箱给群主，领 2 元。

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

## 2. 点「接入」

小窗会勾好需要接入的项目。已接好的项目保持原样。只用 Codex 和生图时，取消其他项目的勾选，点 **接入**。

Windows 没出现小窗时，在助手首页点 **一键接入**。要换密钥，勾选对应项目，点右边的粘贴图标填入新密钥。

## 3. 一键导入

看到 **✓ 导入成功** 就做第 4 步。缺少密钥时，助手会提示并打开浏览器。登录后，只处理小窗里仍在等待的项目。

<a id="_1-创建-api-key"></a>

浏览器显示 **API 密钥** 页时，在对应行点下表的按钮。没有对应密钥，先点 **创建密钥**，名称自定，分组按表选。

| 小窗里的项目 | 网站分组 | 点这个按钮 |
| --- | --- | --- |
| Codex | GPT 开头的编程分组 | **一键导入 Codex** |
| 生图工具 | 专门画图分组 | **一键导入生图工具** |

浏览器询问是否打开助手时点 **打开**。回到小窗查看结果，完成的行会显示 **已导入**。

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

<a id="_3-重新打开-codex-测试"></a>

## 4. 发送测试消息

重新打开 Codex，新建任务，发送 `测试`。收到回复后，再发送 `画一张白底红苹果`，查看对话里生成的图片。

<a id="运行脚本遇到问题"></a>
<a id="_2-运行接入命令"></a>
<a id="command-line"></a>

## 遇到问题

| 提示或现象 | 怎么办 |
| --- | --- |
| 浏览器没打开，或打开的浏览器没有登录 | 点小窗里的 **复制链接**，在已登录的浏览器打开 |
| 网站点 **一键导入** 没反应 | 复制完整密钥，点小窗对应行右边的粘贴图标，粘贴后点 **接入** 或 **重试** |
| 要安装 WebView2 运行库 | 点 **确定** 下载安装 |
| 助手提示电脑的日期时间不对，或 PowerShell 提示「未能为 SSL/TLS 安全通道建立信任关系」 | 右键任务栏右下角的时间，选 **调整日期和时间**，打开 **自动设置时间**，点 **立即同步**，再试一次。时间正确还报错看 [证书报错](/errors/#ssl-trust) |
| 密钥格式不对 | 回后台重新复制完整密钥（带 `****` 的是遮挡过的，不能用） |
| 密钥无效、已停用或过期 | 粘贴对应分组的有效密钥，重新接入 |
| IP 受限或额度已用完 | 已保存密钥，到网站查看这把密钥的限制 |
| 导入成功后提示余额不足 | 密钥已保存，余额恢复后重新打开软件即可 |
| 导入成功后提示网络异常 | 配置已保存，联网后重新打开软件 |
| 提示无法获取或创建密钥 | 有完整密钥就直接粘贴。没有密钥时联网后点 **重试** |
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

<details>
<summary>Mac 使用终端接入</summary>

按 `Command + 空格` 搜索并打开「终端」。先运行下面的命令，按提示粘贴编程分组密钥。

```bash
curl -fsSL https://docs.usegoodai.com/install/codex.sh | bash
```

再运行下面的命令，按提示粘贴专门画图分组密钥，完成后做第 4 步。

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
