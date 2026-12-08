# UseGoodAI Codex 一键配置

一条命令把 Codex App、ChatGPT 和 Codex CLI 的模型请求切换到 UseGoodAI中转站。脚本会写入当前用户的 `~/.codex/config.toml` 和 `~/.codex/auth.json`，写入后自动关闭正在运行的 ChatGPT 软件和 Codex。

## 双击运行：UseGoodAI中转快速接入助手

编号工具 1 是 `1.UseGoodAI中转快速接入助手`，构建入口是 [desktop/build.py](desktop/build.py)，成品位于 `dist/desktop/`：

- Windows `.exe`：窗口程序，源码在 [quick-connect/](quick-connect/README.md)。在网站点「一键导入」打开 `usegoodai://` 链接直接导入。网站导入不了时，切到 Codex 页签，点「手动粘贴 Key」，粘贴密钥后点「一键连接」。
- Apple 芯片 Mac `.app`：打开终端运行 `install/codex.sh`。双击打开时读剪贴板里的 `sk-` 密钥，提示直接回车使用；在网站点「一键导入」时接收同一个 `usegoodai://` 链接，密钥通过 `USEGOODAI_KEY` 交给脚本。Mac 版只能在 Mac 上编译，由 GitHub Actions 打包，见 [desktop/README.md](desktop/README.md)。

网站下载用固定地址，更新时覆盖：

- `https://docs.usegoodai.com/download/usegoodai-quick-connect-windows-x64.exe`
- `https://docs.usegoodai.com/download/usegoodai-quick-connect-mac-arm64.zip`

网页不再提供下载按钮，用户进 QQ 群 1020015031 在群文件下载，或在 Windows PowerShell 运行下面的命令：

```powershell
irm https://docs.usegoodai.com/install/helper.ps1 | iex
```

`install/helper.ps1` 把上面的 Windows `.exe`（直接可运行的程序，不是压缩包）下载到桌面 `UseGoodAI中转快速接入助手.exe` 并打开，助手第一次启动时注册 `usegoodai://`，之后网站的「一键导入」按钮就能调用它。PowerShell 下载的文件没有网络来源标记，不会出现 SmartScreen 的「更多信息 → 仍要运行」。下载失败、下载内容不是 Windows 程序时，脚本提示去群文件下载。

原有在线命令继续使用下面的入口。

## Windows：一条命令接入 Claude

先安装 Claude 桌面版，在 PowerShell 运行：

```powershell
irm https://docs.usegoodai.com/install/claude.ps1 | iex
```

粘贴 Key 后先接入桌面版；已安装 Claude Code CLI 时，用同一个 Key 自动一起接入，未安装时安静跳过。命令下载当前 Windows 助手，运行无需窗口的入口，与窗口共用密钥检查、模型筛选、备份及配置写入逻辑；不要求 WebView2。临时程序运行后清理。脚本入口自 1.1.16 起保持，Windows 1.2.3 兼容官网及微软商店版本，Mac 助手 1.1.15 不变；不提供 Mac 或 Linux 的 Claude 接入脚本。

## Windows

打开 PowerShell，运行：

```powershell
irm https://docs.usegoodai.com/install/codex.ps1 | iex
```

## macOS / Linux / WSL

打开终端，运行：

```bash
curl -fsSL https://docs.usegoodai.com/install/codex.sh | bash
```

## 给 Codex 增加国产模型

在已安装 Codex 的机器上运行对应命令，导入 10 个国产模型；Windows 只读写 `CODEX_HOME` 中的配置和模型文件，Linux 还需要已有 Node.js 16+。官方账号和任意中转站均可导入，默认模型、服务名称、接口和 Key 保留；没有配置时只创建模型目录所需的设置。成功导入后自动关闭 ChatGPT/Codex。重新打开 App 并新建任务选择模型。重复运行同一命令就是更新。

Windows：

```powershell
irm https://docs.usegoodai.com/install/codex-models.ps1 | iex
```

Linux/macOS（同一入口自动识别系统）：

```bash
curl -fsSL https://docs.usegoodai.com/install/codex-models.sh | sh
```

Linux 使用本机已有 Node.js 16+，脚本不会自动安装依赖。模型设定、完整源码、自动测试、独立审查与桌面待验收项目在 [codex-domestic-models](codex-domestic-models/README.md) 内维护。

## 恢复官方登录

Windows 运行 `irm https://docs.usegoodai.com/install/codex-restore.ps1 | iex`，macOS / Linux / WSL 运行 `curl -fsSL https://docs.usegoodai.com/install/codex-restore.sh | bash`。脚本先备份 `config.toml` 和 `auth.json`，再删除 `config.toml` 根部的 `model_provider`、`model`、`review_model` 和全部 `[model_providers.*]` 段，并清空 `auth.json`；其它配置保留。完成后退出 Codex，重新打开用官方账号登录。

## 使用过程

1. 在终端明文输入 UseGoodAI中转站API Key。Key 必须以 `sk-` 开头；输入为空或格式错误时会提示重新输入。网站生成的命令通过环境变量 `USEGOODAI_KEY` 传入密钥，格式正确时不再询问，格式错误时提示后改为手动输入：

   ```powershell
   $env:USEGOODAI_KEY='sk-…'; irm https://docs.usegoodai.com/install/codex.ps1 | iex
   ```

   ```bash
   curl -fsSL https://docs.usegoodai.com/install/codex.sh | USEGOODAI_KEY='sk-…' bash
   ```

   写入前请求 `GET https://api.usegoodai.com/v1/usage` 检查密钥：401/403、`isValid` 为 false、密钥过期或额度用完时提示并重新输入；余额为 0 时提示后继续写入。检查不了时说明原因后继续写入：10 秒内没有回应提示“网络超时”（curl 退出码 28；PowerShell 5.1 的 `WebException` 状态为 Timeout，PowerShell 7 为 `TaskCanceledException`/`TimeoutException`），连接失败提示“连不上 UseGoodAI 服务器”，其它 HTTP 状态或返回不是约定的 JSON 时提示“服务器暂时出错”并带状态码。
2. 已有 `config.toml` 或 `auth.json` 时，脚本自动创建时间戳备份，再写入新配置；没有旧文件时直接创建。
3. 写入完成后，脚本自动关闭当前用户下名称为 `codex` 和 `chatgpt` 的进程，包括 ChatGPT 软件、Codex CLI 和 VS Code 的 Codex 插件，正在运行的任务会中断。脚本只关闭，不重新打开；关闭失败时提示重启电脑，未检测到时提示启动软件测试。
4. 重新打开 App 并新建任务，或启动新的 Codex CLI 会话，发送 `测试`。

## 写入结果

- API 地址：`https://api.usegoodai.com`
- 默认模型：`gpt-6.1-sol`
- 复核模型：`gpt-6.1-sol`
- 推理强度：`high`
- provider：`OpenAI`
- 鉴权：`requires_openai_auth = true`，使用 `auth.json` 中的 API Key
- Goal：`goals = true`
- 图片生成：`image_generation = true`
- 网络访问：`network_access = "enabled"`
- 不写入沙盒或审批字段

## 仓库结构

```text
quick-connect/       快速接入助手：Windows 窗口版（Go + Wails）、Mac 启动器 macapp/
desktop/             双击成品的启动器和打包程序
install/
  codex.ps1
  codex.sh
  helper.ps1
  codex-restore.ps1
  codex-restore.sh
  codex-models.ps1
  codex-models.sh
codex-domestic-models/
  README.md
  src/
  tests/
  install/
tests/
  installers.sh
  fake_usage_server.py   检查密钥用的本地假服务器
```

运行本地检查：

```bash
bash tests/installers.sh
```

检查密钥的请求全部转到 `tests/fake_usage_server.py`，不访问真实接口，也不用真实密钥。

Mac 使用系统自带的 Bash 3.2 验证兼容性；其它机器可通过 `INSTALLER_TEST_BASH` 指定已有的 Bash 3.2：

```bash
INSTALLER_TEST_BASH=/bin/bash /bin/bash tests/installers.sh
INSTALLER_TEST_LOCALE=en_US.ISO8859-1 INSTALLER_TEST_BASH=/bin/bash /bin/bash tests/installers.sh
```

第二条在 Mac 自带的非 UTF-8 语言环境下重跑，覆盖中文标点紧跟变量时的余额显示、HTTP 错误提示和 sudo 提示；Linux 使用已安装的对应语言环境，并通过 `LOCPATH` 指定本地语言环境目录。

`reference/original/` 是不进 Git 的本机对照材料，没有时跳过两项参考文件检查。临时文件建在 `TMPDIR`（默认系统临时目录）。

## 发布前在 Actions 测试真实使用流程

修改、打包和发布工具前，按[发布前真实环境测试](发布前真实环境测试.md)在 GitHub 托管的 Mac、Windows 环境执行相关用例。除脚本与后端回归外，要尽可能从交付成品启动工具、重新打开真实 Codex 主窗口、选择模型并新建任务，覆盖升级、权限、网络失败和配置保留等实际使用问题。

测试只使用假 Key 和本地模拟接口，不要求用户提供真实 Key 或专用机器。逐项记录通过、失败和未验证范围；新增桌面测试属于测试流程，不新增合并或发布门禁。流程版本和变更记录在上述文档维护。

## 部署

原 GPT 脚本和还原脚本 `codex-restore.*` 在 `install/` 里维护；国产模型导入脚本只在 `codex-domestic-models/` 内开发、构建和测试，再手动复制交付物到本目录的 `install/`。把要发布的脚本复制到文档站部署位置，再提交并推送：

```bash
cp install/codex.sh install/codex.ps1 install/helper.ps1 install/codex-restore.sh install/codex-restore.ps1 ../docs/public/install/
cp codex-domestic-models/install/codex-models.sh codex-domestic-models/install/codex-models.ps1 install/
cp install/codex-models.sh install/codex-models.ps1 ../docs/public/install/
# 先手动触发 Actions 的 Mac 打包并下载产物，见 desktop/README.md
(cd desktop && python3 build.py --mac-launcher <产物里的 Contents/MacOS/launcher>)
cp dist/desktop/download/usegoodai-quick-connect-windows-x64.exe dist/desktop/download/usegoodai-quick-connect-mac-arm64.zip ../docs/public/download/
```

线上下发的是 `docs/public/install/` 和 `docs/public/download/` 里的那一份。文档站的测试会检查脚本两处一致、Mac 下载包内的 `install.sh` 与线上 `codex.sh` 一致，忘记复制时测试不通过。下载文件的中文文件名由 `docs/public/_headers` 的 `Content-Disposition` 给出。
