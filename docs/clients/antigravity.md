---
title: Antigravity 接入
sidebarTitle: Antigravity 接入
---

# Antigravity 接入

Antigravity（反重力）是 Google 的 AI 编程助手，能写代码、改文件、跑命令。按下面 4 步接入后，**App 桌面版**和 **CLI 终端版**（命令 `agy`）都用本站的 Gemini 模型。本文不讲 Antigravity IDE 和 Gemini CLI。

## 1. 创建 Gemini 密钥

后台 **API 密钥** 页建一把 **Gemini 分组**的密钥并复制（建法见 [快速开始](/quick-start#_1-创建-api-key)）。

## 2. 安装 Antigravity

到 [官网下载](https://antigravity.google/download)，二选一安装即可：

| 版本 | 怎么用 |
| --- | --- |
| Antigravity App | 桌面窗口里对话 |
| Antigravity CLI | 终端里输入 `agy` |

## 3. 一键接入

### Windows

1. [下载接入助手](/download/usegoodai-quick-connect-windows-x64.exe)，双击打开。提示“已保护你的电脑”时点 **更多信息** → **仍要运行**。
2. 点右上角 **Antigravity**，粘贴密钥，点 **一键连接 Antigravity**。
3. App：彻底退出后从开始菜单或桌面重新打开。CLI：关闭整个终端程序（包括 Windows Terminal），从开始菜单重新打开，运行 `agy`。

App 和 CLI 共用这份设置，接一次两个都能用。

### Mac / Linux

App 和 CLI 各接一次，只装了哪个就接哪个。

<details>
<summary>接入 App 桌面版</summary>

1. 彻底退出 App。
2. 打开终端，粘贴运行，按提示粘贴密钥：

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash
```

3. 接好后 App 自动打开。Linux 提示找不到 App 时，粘贴 App 解压后的文件夹路径，只需填一次。

以后用这条命令打开 App：

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash -s -- open
```

Mac 不想用命令时，可用 [接入助手](/download/usegoodai-quick-connect-mac-arm64.zip)：首次打开到「系统设置 → 隐私与安全性」点「仍要打开」，再点 **Antigravity**。

</details>

<details>
<summary>接入 CLI 终端版</summary>

1. 打开终端，粘贴运行，按提示粘贴密钥：

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash -s -- cli
```

2. 重开终端，运行 `agy`。

</details>

## 4. 发送测试消息

新建对话，发送 `测试`。能回复，并且后台使用记录里有这次调用，就接好了。

<details>
<summary>改了哪些设置</summary>

只改当前用户的环境变量或接入配置（`connection.json`、终端启动配置），不需要管理员权限。

</details>

<details>
<summary>改回官方登录</summary>

Windows：在助手的 Antigravity 页面点 **恢复接入前设置**。

Mac / Linux：在终端运行对应命令：

```bash
# 恢复 App
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash -s -- restore
# 恢复 CLI
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash -s -- cli-restore
```

重新打开 App 或终端，就回到原来的登录方式。

</details>
