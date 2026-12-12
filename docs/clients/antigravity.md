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

### Windows 和 Apple 芯片 Mac

1. 退出 Antigravity App 和正在运行的 `agy`。Mac 的 App 低于 2.37.0、CLI 低于 1.5.22 时先升级。
2. 打开[Windows 接入助手](/download/usegoodai-quick-connect-windows-x64.exe)或 [Mac 接入助手](/download/usegoodai-quick-connect-mac-arm64.zip)。[首次打开遇到拦截](/quick-start#quick-connect-helper)时按系统提示放行。
3. 在小窗只勾选 **Antigravity**，点这一行右边的粘贴图标，填入 Gemini 分组密钥，点 **接入**。Windows 没看到小窗时点 **一键接入**。
4. 看到 **导入成功** 后，从原来的入口重新打开 App。用 CLI 时，关闭整个终端程序再打开，运行 `agy`。

### Linux 和 Mac 终端

Mac 和 Linux 也能通过终端接入。Linux 需有 Python 3，App 低于 2.37.0、CLI 低于 1.5.22 时先升级。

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

Windows 改当前用户的环境变量。Mac 和 Linux 改当前用户的 `~/.gemini/config/config.json`。不需要管理员权限。Mac 和 Linux 的密钥保存在权限为 600 的用户配置文件中。

</details>

<details>
<summary>改回官方登录</summary>

Windows：在助手的 Antigravity 页面点 **恢复接入前设置**。

Mac / Linux：退出 App 和 agy，在终端运行：

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash -s -- restore
```

App 和 CLI 一起恢复到首次接入前的持久配置。Mac 临时网关变量的备份位置会在终端显示。

重新打开 App 或终端，就回到原来的登录方式。

</details>
