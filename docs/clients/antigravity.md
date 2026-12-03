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

### Mac

已实测 Antigravity App 2.37.0、CLI 1.5.22。低于这两个版本先升级。App 和 CLI 共用当前用户的配置，接一次两个都能用。

1. 彻底退出 App（Cmd-Q）及正在运行的 agy。
2. 打开 [Mac 接入助手](/download/usegoodai-quick-connect-mac-arm64.zip)，首次打开到「系统设置 → 隐私与安全性」点「仍要打开」。选择 **Antigravity** → **1. 接入/换 Key**，按提示输入密钥；也可在网站 API 密钥页点一键导入。
3. 从程序坞（Dock）或「应用程序」正常打开 App；CLI 关闭整个终端程序再打开，运行 `agy`。

不使用助手时，第 2 步也可直接在终端运行：

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash
```

### Linux

App 和 CLI 各接一次，只装了哪个就接哪个。

<details>
<summary>接入 App 桌面版</summary>

1. 彻底退出 App。
2. 打开终端，粘贴运行，按提示粘贴密钥：

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash
```

3. 接好后 App 自动打开。提示找不到 App 时，粘贴 App 解压后的文件夹路径，只需填一次。

以后用这条命令打开 App：

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash -s -- open
```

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

Windows 改当前用户注册表环境变量；Mac 改当前用户的 `~/.gemini/config/config.json`；Linux 改接入配置和终端启动配置。不需要管理员权限。Mac 密钥保存在权限为 600 的用户配置文件中。

</details>

<details>
<summary>改回官方登录</summary>

Windows：在助手的 Antigravity 页面点 **恢复接入前设置**。

Mac：退出 App 和 agy，双击助手选 **Antigravity** → **3. 恢复官方登录**，App 和 CLI 同时恢复；也可运行下方恢复 App 命令。

Linux：在终端运行对应命令：

```bash
# 恢复 App
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash -s -- restore
# 恢复 CLI
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash -s -- cli-restore
```

重新打开 App 或终端，就回到原来的登录方式。

</details>
