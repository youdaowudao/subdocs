---
sidebarTitle: Codex
---

# Codex

Codex 是 OpenAI 的编程助手，能读代码、改文件、运行命令。第一次接入 UseGoodAI 按 [快速开始](/quick-start) 操作。

## 安装 Codex

<!-- 2026-12-23 文档版本 0.1.79，Windows 安装改为微软商店优先，补充官网和 QQ 群下载。 -->

Codex 在 **ChatGPT** 桌面应用里，装好 ChatGPT 就能用 Codex。

### 方法一：微软商店安装（推荐）

点击 <a href="ms-windows-store://pdp/?productid=9PLM9XGG6VKS"><strong>打开微软商店的 ChatGPT 页面</strong></a>，浏览器询问时点 **打开**，然后在商店里点 **获取** 或 **安装**。

点击后没有弹出商店，就从开始菜单打开：

1. 按键盘上的 `Win` 键，或点任务栏的 **开始** 按钮。
2. 直接输入 `Microsoft Store`，点搜索结果左上角第一个。
3. 在商店顶部搜索 `ChatGPT`，选择发行者为 **OpenAI** 的那个，点 **获取** 或 **安装**。

### 方法二：官网下载

打开 [ChatGPT 官网下载页](https://chatgpt.com/download/)，选择 Windows。网页打不开时，用方法一或方法三。

### 方法三：QQ 群下载

加入 QQ 群 <span style="color: #d93025;"><strong>1020015031</strong></span>，在群文件里下载安装包，下载后双击安装。

### 在终端里使用 Codex CLI

只用桌面应用时跳过这一步。需要在终端里使用时运行：

::: code-group

```powershell [Windows]
winget install OpenJS.NodeJS.LTS
npm install -g @openai/codex
codex --version
```

```bash [Mac]
npm install -g @openai/codex
codex --version
```

```bash [Linux / WSL]
sudo apt update
sudo apt install -y nodejs npm
npm install -g @openai/codex
codex --version
```

:::

WSL 里的 Codex 读取 WSL 的 `~/.codex`，不读取 Windows 用户目录。

## 本目录

| 你要做什么 | 进入 |
| --- | --- |
| 不运行脚本，手动写配置 | [手动配置](/codex/manual-config) |
| 接入后保留 ChatGPT 登录和手机连接 | [保留 ChatGPT 登录](/codex/chatgpt-login) |
| 查 `/goal`、`/resume` 等命令什么时候用 | [常用命令](/codex/commands) |
| 用 profile、多会话、权限和项目规则 | [进阶用法](/codex/advanced) |
| 创建和复用 Skill | [Skills](/codex/skills) |
| 用 Superpowers 固定开发流程 | [Superpowers](/codex/superpowers) |
| 安装 Git、ripgrep 等配套工具 | [周边工具](/codex/tools) |
| 让 AI 帮你用 Git 提交、推送和备份 | [Git 妙用](/codex/git) |
| Windows 上 Codex 日志库频繁写盘 | [日志写盘](/codex/log-sqlite) |

## 常见问题

| 遇到的问题 | 处理方法 |
| --- | --- |
| `codex` 命令不存在 | 重新打开终端；确认 `npm install -g @openai/codex` 执行成功 |
| Windows 配好了，WSL 里不生效 | 在 WSL 里重新配置 `~/.codex` |
| `401 Unauthorized` | 重新复制 `auth.json`，检查 Key 是否完整、前后有没有空格 |
| `403` 或 `model not found` | Key 换成支持 `config.toml` 中模型的 GPT 分组 |
| 自己填写 `base_url` 后报错 | Codex 填 `https://api.usegoodai.com`，不加 `/v1` |

其他报错看 [报错与踩坑](/errors/)。
