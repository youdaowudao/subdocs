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
2. 切到 **Antigravity** 页签，点 **手动粘贴 Key**，粘贴密钥，点 **一键连接**。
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

已实测 App 2.37.0、CLI 1.5.22 所用的原生配置。低于这两个版本先升级；本机需已有 Python 3。App 和 CLI 接一次即可。

1. 完全退出 Antigravity App 和正在运行的 agy。
2. 打开终端，运行下面命令，按提示输入密钥：

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash
```

找不到 App 时，输入官方 App 解压后的文件夹路径。

3. 从原桌面菜单或解压文件夹正常打开 App；CLI 关闭整个终端程序再打开，运行 `agy`。

## 4. 发送测试消息

新建对话，发送 `测试`。能回复，并且后台使用记录里有这次调用，就接好了。

<details>
<summary>改了哪些设置</summary>

Windows 改当前用户注册表环境变量；Mac 和 Linux 改当前用户的 `~/.gemini/config/config.json`。不需要管理员权限。Mac 和 Linux 的密钥保存在权限为 600 的用户配置文件中。

</details>

<details>
<summary>改回官方登录</summary>

Windows：在助手的 Antigravity 页面点 **恢复接入前设置**。

Mac / Linux：退出 App 和 agy，在终端运行：

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash -s -- restore
```

App 和 CLI 同时恢复。Mac 也可双击助手选 **Antigravity** → **3. 恢复官方登录**。

重新打开 App 或终端，就回到原来的登录方式。

</details>
