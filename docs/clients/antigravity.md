---
title: Antigravity 接入
sidebarTitle: Antigravity 接入
---

# Antigravity 接入

Antigravity（反重力）是 Google 的 AI 编程助手，能写代码、改文件、跑命令。接入后，**App 桌面版**和 **CLI 终端版**（命令 `agy`）都用本站的 Gemini 模型。Windows 会更新当前用户的网关变量，Mac 和 Linux 会写入 `~/.gemini/config/config.json`。本文不适用于 Antigravity IDE 和 Gemini CLI。

<a id="_2-安装-antigravity"></a>

## 1. 安装 Antigravity

到[官网下载](https://antigravity.google/download)需要的版本。两种都安装时会一起接入。

| 版本 | 怎么用 |
| --- | --- |
| Antigravity App | 桌面窗口里对话 |
| Antigravity CLI | 终端里输入 `agy` |

<a id="_3-一键接入"></a>

## 2. 接入 Antigravity

### Windows 和 Apple 芯片 Mac

1. 退出 Antigravity App 和正在运行的 `agy`。Mac 的 App 低于 2.37.0、CLI 低于 1.5.22 时先升级。
2. 打开[接入助手](/quick-start#quick-connect-helper)。Windows 没看到小窗时，打开 Antigravity 页签，点 **全自动导入**。
3. 在小窗勾选 **Antigravity**，点 **接入**。
4. Antigravity 这一行显示 **✓** 后，从原来的入口重新打开 App。用 CLI 时，关闭整个终端程序再打开，运行 `agy`。

<a id="_1-创建-gemini-密钥"></a>

<details>
<summary>使用指定的 Gemini 密钥</summary>

在后台 **API 密钥** 页复制 **Gemini 分组** 的完整密钥。有需要时先创建这一组的密钥。使用接入助手时，在 Antigravity 这一行点粘贴图标填入密钥。

</details>

### Linux 和 Mac 终端

Linux 需要 Python 3。App 低于 2.37.0、CLI 低于 1.5.22 时先升级。

1. 完全退出 Antigravity App 和正在运行的 agy。
2. 先在后台 **API 密钥** 页复制 **Gemini 分组** 的密钥，再打开终端运行下面的命令，按提示粘贴密钥。

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash
```

找不到 App 时，输入官方 App 解压后的文件夹路径。

3. 从原来的入口打开 App。使用 CLI 时，关闭整个终端程序再打开，运行 `agy`。

<a id="_4-发送测试消息"></a>

## 3. 发送测试消息

新建对话，发送 `测试`。能回复，并且后台使用记录里有这次调用，就接好了。

<details>
<summary>改了哪些设置</summary>

Windows 改当前用户的环境变量。Mac 和 Linux 改当前用户的 `~/.gemini/config/config.json`。不需要管理员权限。Mac 和 Linux 的密钥保存在权限为 600 的用户配置文件中。

</details>

<details>
<summary>改回官方登录</summary>

Windows 在助手的 Antigravity 页面点 **恢复接入前设置**。

Mac 和 Linux 先退出 App 和 `agy`，再运行下面的命令。

```bash
curl -fsSL https://docs.usegoodai.com/install/antigravity.sh | bash -s -- restore
```

App 和 CLI 一起恢复到首次接入前的持久配置。Mac 如有临时网关变量，终端会显示备份位置，临时值不会自动恢复。

重新打开 App 或终端，就回到原来的登录方式。

</details>
