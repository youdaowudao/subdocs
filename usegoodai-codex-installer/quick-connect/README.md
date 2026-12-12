# UseGoodAI中转快速接入助手

编号工具 1，把 Codex 切到 UseGoodAI；Windows 版还能把 Claude 桌面版（Claude App）切到 UseGoodAI。两个系统都接收网站「一键导入」生成的同一种 `usegoodai://` 链接：

- **Windows**：单个 `.exe`，双击打开窗口，再点网站的导入链接。导入不了时点「手动粘贴 Key」。源码在本目录根部。
- **Mac**：终端 `.app`，没有窗口。双击时从剪贴板读密钥；点导入链接时把链接里的密钥交给终端里的 `install/codex.sh`。启动器源码在 [macapp/](macapp/)，见下文「Mac 版」。

技术选型：Go 1.25 + Wails v2（WebView2）。不需要管理员权限；系统缺少 WebView2 时弹出中文提示并打开微软下载页。

## Windows 1.2.12（2026-12-12，待发布）

- 内置生图程序和 Skill 更新至 0.10.13，支持 Nano Banana 3 文生图、局部编辑、双参考和透明 PNG。保留 1.2.11 的国产模型更新，助手操作、Key 和升级入口不变。

## Windows 1.2.11（2026-12-12，待发布）

- 「国产模型」页说明首次导入会加入 GPT-6.3 Astra，已有目录时提示重新导入。沿用操作前确认、导入、移除和更新机制。
- 内置导入脚本 1.0.4，保留 10 个国产模型。Mac 助手仍为 1.1.20，合集第三个 Mac App 更新至 1.0.4。本地界面与发布文件检查通过，桌面结果见[本轮验收记录](../test-records/20261212-domestic-models-104.md)。

## Windows 1.2.10（2026-12-08，验收候选）

- Codex、Claude、Antigravity 各用一张卡显示接入步骤或接入状态。已接入时显示密钥名和打码后的 Key。打开「手动粘贴 Key」可连接或换密钥。
- Codex 页的生图、国产模型、中文化卡片只显示名称和状态。点页脚「检查更新」手动查看结果，有新版时仍在标题行右侧更新并重启。点 QQ 群号可复制。
- 网站导入、剪贴板读取、工具执行及更新下载沿用现有逻辑。无需配置或迁移。Mac 助手仍为 1.1.20。

## Windows 1.2.9（2026-12-07，发布准备）

- 三个接入页签把网站「一键导入」放在首屏上方，粘贴 Key 和「一键连接」在下方作为备用入口。Codex 页把生图工具、国产模型、中文化、检查更新排成两行。
- 启动时静默检查更新，手动检查显示结果及失败原因。有新版时从窗口标题行右侧更新并重启。网站导入、工具执行和更新下载沿用原有逻辑。

- Win10/Win11 x64 实际首屏、中文化卡启动 PowerShell、Windows 更新与现有三项门禁通过。完整中文化及 Claude 渠道补验的限制见[验收记录](../test-records/20261207-windows-assistant-129.md)。

## Windows 1.2.8（2026-12-05，发布准备）

- 仅随包更新生图视频工具至 0.10.12，支持视频参考秒计费、最高预计冻结与安全费用结果；复用原安装/升级按钮和 Key 保留逻辑。
- Mac 助手 1.1.20、国产模型 1.0.3 及其他接入功能保持。Mac 第二个生图 App 同步 0.10.12。
- 假 Key、本地模拟接口的工具、图形升级与真实桌面验证结果见[本次验收记录](../test-records/20261205-video-billing-v01012.md)；正式发布尚未授权。

## Windows 1.2.7（2026-12-03，统一发布候选）

- 内置已经冻结的生图视频工具 0.10.11：新增 Grok Imagine Image 2.0、Nano Banana 2.1、文字转语音四种格式与可选音色，支持通过主站模型目录发现视频生成和单源编辑规格。更新沿用原按钮、原 Key 和安装失败保护，不新增图形接入功能。
- 保留 Windows 1.2.6 的 Antigravity、Claude、国产模型和启动守护功能；Mac 助手 1.1.20、Shell 1.0.7、国产模型导入 1.0.3 不变，合集独立 Mac 生图 App 同步至 0.10.11。
- 统一候选使用合成 Key 和本地模拟接口；Windows 11 ARM 的原生窗口升级/交接、四端原生安装、Mac 完整签名实际打开、Antigravity 三平台、VPN 及同步进度专项和既有三项发布门禁均通过。详见[统一合集验收记录](../test-records/20261203-unified-tools.md)，正式网站发布状态以实际线上核对为准。

## Shell 1.0.7 / Mac 1.1.20（2026-12-03，验收候选，未正式发布）

- Linux 接入从旧进程环境和 Shell 启动块切换到与 Mac 相同的原生用户文件 `~/.gemini/config/config.json`。App 与 CLI 共用，原普通启动入口不需助手注入；兼容原终端命令、自选解压路径及旧受管档迁移，冲突、权限验证和事务回退沿用现有机制。Linux 已有 Python 3 用于 JSON；官方 App 版本读取包内公开元数据，不启动 App 查询。实测发现 CLI 非对话后台升级进程会残留，Linux 仅识别确切 CLI 的升级进程，不误拦接入，也不终止任何用户进程。
- Mac 1.1.20 仅同步同一 Shell 资源并递增成品版本，原生 Mac 路径、菜单、网页和命令行为保留；Windows 1.2.6 冻结。
- 本地 14 项 Shell 输入与配置回归、Go connect/macapp，以及 Debian 13.7 x64 Xvfb/Openbox 上实际官方 App 2.37.0 两次 GIO 普通入口与换 Key 后再打开、CLI 1.5.22 两次对话、旧档迁移、恢复官方登录均通过（合成网关，已对照截图与真实请求）。正式 GitHub Ubuntu 24.04 真实 Linux 验收同样通过，Mac 同资源回归、冻结签名成品精确入口及原三项门禁已经通过。详见[Linux 验收记录](../test-records/20261203-antigravity-linux.md)。

## Mac 1.1.19 / Shell 1.0.6（2026-12-03，验收候选，未正式发布）

- 修复 Mac 系统 Bash 3.2 在中文标点前解析未加花括号变量造成的错误提示截断；实际签名成品的假 Key 拒绝测试发现 HTTP 状态码和外来网关字段名显示不完整。原生用户配置接入、两次普通 App 启动/对话、CLI、网站链接、换 Key 和恢复的产品逻辑不变。
- 本次重新构建新版本签名成品。Mac Apple 芯片官方 App 2.37.0、CLI 1.5.22 的正常入口、网站和终端共享配置、换 Key、恢复实测以及冻结成品命令/网页拒绝假 Key 均通过。旧 1.1.18 是未发布测试候选。Windows 1.2.6 冻结，Linux 的原接入方式保持。详见[Mac 验收记录](../test-records/20261203-antigravity-mac.md)。

## Mac 1.1.18 / Shell 1.0.5（2026-12-03，开发候选，未正式发布）

- 修复 Mac App 从程序坞 / Finder 正常启动仍显示 Google 登录的问题。新版原生用户文件 `~/.gemini/config/config.json` 已在官方 App 2.37.0/CLI 1.5.22 合成网关实验中证实可读；官方尚未明确文档化这个 gateway 路径。此次 Mac 助手菜单、网站导入、命令与站点 Shell 共用同一份实现，一次接入 App 和 CLI。
- 保留其他用户设置，仅写网关与所需模型字段，记录受管指纹和恢复所需模型原值；拒绝外部网关、管理员配置及冲突环境。原受管旧档在成功迁移后去除，不改应用签名或全局会话环境，不新增常驻程序。接入前退出 App 和 agy，真实 Key 不作命令参数，用户配置 600。
- Windows 1.2.6 冻结，Linux Shell 的现有接入行为不变；Linux 最新 App 是否支持同一原生文件另行实测。候选本地 Go 和 Linux Shell 六项回归、[Mac 构建和打包](https://github.com/youdaowudao/subdocs/actions/runs/47077271386)通过。Mac App 两次普通入口、新 Terminal CLI、换 Key、恢复及网站入口实测得到正确结果（合成网关）。后续干净 Mac 精确成品测试发现 Bash 3.2 错误提示截断，1.1.19 修复后取代此未发布候选。Linux 新文件路径的 App 两次 GIO 普通启动、CLI 对话和恢复实测已通过（[Linux 研究](https://github.com/youdaowudao/subdocs/actions/runs/47081222726)，Ubuntu 24.04 虚拟 X11），暂不改变 Linux 交付行为。真实中转鉴权、计费、重启、第二 GUI 账户、Intel 未验证。

## Windows 1.2.6（2026-12-03，候选，未正式发布）

- 完善已有 Antigravity 接入：仍写当前用户注册表的四项原生网关配置，提交前核对、写后读回、失败回退；保存完成后才通知 Windows 刷新环境。通知未确认时明确提示注销重登，而非宣称连接成功。请从原开始菜单/桌面入口启动新版 App，CLI 关闭整个终端再打开。
- 只读检查外来管理员、机器或额外网关配置；发现冲突不覆盖。保留既有接入前备份及无关后续修改，关键地址/密钥/协议被外部修改时停止自动重配或恢复，防止拼接不同网关的凭据。状态显示已保存配置或需检查，实际回复仍需在客户端验证。
- 保留 Mac 1.1.17、Shell 1.0.4 及其它工具的现有行为；不改主站、数据库和计费。Windows 正常 Explorer 启动与最新版真实客户端回归属于本候选的验收范围。
- 本地 Go connect/macapp、定向竞态检查、前端及 Windows amd64 构建/PE 版本资源检查通过。[Windows 11 ARM 实验](https://github.com/youdaowudao/subdocs/actions/runs/46916114907)：官方 CLI 1.5.22 由 Explorer 打开普通 CMD / PowerShell 后收到模拟网关回复，更换 Key 与恢复均通过；CLI 1.5.18 收到回复，测试结束时原生更新进程短暂持有测试目录锁。App 2.37.0 初次在 Windows 隐私设置遮挡下未验证；[实际桌面补验](https://github.com/youdaowudao/subdocs/actions/runs/47041831808)完成系统正常向导和键鼠探针，Explorer 原入口两次打开 App、新建对话及唯一模拟网关回复均通过（实际前台截图、输入、请求和回复一致）。先前助手截图遮挡的用例已重新补测并按实际窗口、普通鼠标、键盘、最终界面核对。最终冻结提交的 [Antigravity 三平台回归](https://github.com/youdaowudao/subdocs/actions/runs/47046365554)、[Windows 助手完整回归](https://github.com/youdaowudao/subdocs/actions/runs/47046365537)、[Windows 启动稳妥性](https://github.com/youdaowudao/subdocs/actions/runs/47046365509)及既有三项发布门禁均成功。另经[原始入口补验](https://github.com/youdaowudao/subdocs/actions/runs/47053039152/attempts/2)，同源码 loopback 夹具的 Antigravity 界面手工接入与恢复、Windows 系统 v2 网页链接、EXE 命令 connect/status/restore 全部实测成功，三组独立合成请求及持久配置匹配；不改变产品 EXE。详见[验收记录](../test-records/20261203-antigravity-windows.md)。仍为未发布候选。

## Windows 1.2.5 / Mac 1.1.17 / Shell 1.0.4（2026-11-27）

- Windows 1.2.5：增加 Antigravity App / CLI 接入页，接收网站 v2 的 `app=antigravity` 导入链接；通过当前用户的四项 `AGY_LLM_GATEWAY_*` 环境变量接入 Gemini 原生网关，识别已安装的 App 或 CLI；退出 App 或重开终端运行 `agy` 生效。恢复只撤销助手写入且未被外部修改的值。无需管理员权限，不修改 App。
- Mac 1.1.17：网站链接直达 Antigravity；双击助手选择 Codex 或 Antigravity，后者通过终端菜单连接、打开、恢复。密钥与模型保存在当前用户目录，启动时仅传给官方 App；原 Codex 安装脚本保持不变。
- macOS / Linux 接入脚本 1.0.4：直接在终端运行 Shell 命令（connect/open/restore），不下载或交付单独的 Linux 可执行包；与 Mac 助手共用用户级配置。Linux 只检查预设目录，找不到时填写实际解压目录或程序路径，接入成功后复用；终端输入 Key 可见。新增 `cli` / `cli-restore`：CLI 用相同原生网关，写入当前终端的托管环境配置，重开终端直接运行 `agy`；CLI 与 App 在 Mac/Linux 可各自配置和恢复。无需 sudo。
- 三平台只调用已有 Gemini 原生模型列表，按 Key 分组导入文本模型；未改主站后端、计费、现有 Codex、Claude、生图及国产模型业务。正式下载使用本次已核验的 Windows EXE、Mac 签名 App，合集保留既有 Mac 生图及国产模型工具。本次支持官方 Antigravity App 和 CLI，不接入独立 IDE 或 IDE 插件。
- 测试：本地 Go、前端、终端交互回归及 [Windows、Mac、Linux 官方 App / CLI 实测](https://github.com/youdaowudao/subdocs/actions/runs/45952148628) 全部通过；真实 CLI Key 鉴权和计费未验。详见测试记录。

## Windows 1.2.3（2026-11-26）

- 修复 Microsoft Store 安装的 Claude 桌面版被误判为未安装：官网版和商店版使用不同的 MSIX 包身份；用 Windows 当前用户的应用注册信息定位配置，不再以残留目录为安装依据。
- 同一操作复用检测结果；区分检测失败与未安装。关闭桌面版同时检查官方包身份和程序所在安装目录，保留独立 Claude Code CLI。
- 密钥检查、模型筛选、配置合并、备份和恢复逻辑沿用原实现；Windows 窗口和命令共用本次修复。Mac 1.1.15、生图和国产模型成品保持不变。真实 Windows 验收及发布状态见 [测试记录](../test-records/20261126-claude-store.md)。

## Windows 1.2.2（2026-11-21）

- 生图和国产模型入口下面新增「一键中文化（没有梯子才需要）」。点击后打开独立 PowerShell 显示完整过程并留存记录，成功五秒关闭本次窗口，失败保留。
- 长运行记录路径自动换行，避免横向滚动条。执行逻辑复用未单独发布的 1.2.1 候选。
- Windows 10 的 1.2.1 五项功能已通过，不重跑；1.2.2 的实际失败窗口、长路径自动换行及恢复已补测通过。Windows 11 x64 的 1.2.2 五项完整功能及长路径显示通过，详见 [验收记录](../test-records/20261120-chinese-ui.md)。原中文化脚本及 Mac 成品保持。

## Windows 1.2.1（2026-11-20，未单独发布的候选）

- 生图和国产模型入口下面新增小按钮「一键中文化（没有梯子才需要）」，无需填写 Key。点击后打开独立 PowerShell 显示完整过程，脚本与已发布中文化 1.1.6 字节一致。
- 每次完整记录自动保存到现有 logs 目录；成功后五秒倒计时关闭本次 PowerShell，失败保留窗口。助手和用户其他终端保持打开，不增加小记录框。
- 只新增启动、记录及关闭包装，不改缓存算法、接入配置或 Mac 成品。Windows 10 五项实际按钮验收通过；最终 1.2.2 完成 Win11 验收，本候选未单独发布。

## Windows 1.2.0（2026-11-18）

- 打开助手后会在后台检查新版。有新版时点「更新并重启」。程序校验通过后才会启动新版。新版成功开窗后，继续双击原来的助手也会打开新版。
- 旧正式版的用户需要先手动换到 1.2.0。从 1.2.0 开始，后续版本可以在 Windows 助手中更新。

## Windows 1.1.21（2026-11-18）

- 内置生图工具 0.9.7。删掉生图工具目录后，照常在网站点一键导入，助手会用留下的官方 Skill 恢复安装并保存画图 Key。
- Codex 和 Claude 页面直接引导到网站 API 密钥页，说明该选择哪个分组。生图和国产模型入口显示用途以及安装或导入状态。
- 复用 Windows 助手已有的画图链接和校验流程。Mac 生图 App 同步到 0.9.7。

## Windows 1.1.16（2026-11-17）

- 新增 `irm https://docs.usegoodai.com/install/claude.ps1 | iex`：下载同一个 Windows 助手，以 `--claude-connect` 运行，无需窗口或 WebView2。Key 经标准输入传入，结果以 UTF-8 JSON 经标准输出返回；脚本显示中文结果并清理下载的临时程序。
- 命令与窗口共用 `Service.ConnectClaude`：先接入桌面版，再自动接入已安装的 Claude Code CLI。去掉原来的询问；没安装 CLI 时不提示、不创建 CLI 配置。桌面版成功而 CLI 配置失败时保留桌面版结果，明确报告 CLI 失败，重新运行可重试。
- 仅支持 Windows。Mac 助手及其成品保留 1.1.14，生图与国产模型版本不变。测试记录见 [Windows Claude 一键接入命令](../test-records/20261117-claude-command.md)。

## 1.1.14（2026-11-13）

- 修复多台 Windows 11 电脑“一打开就闪退”：WebView2 数据目录出问题时旧版卡在后台不出窗口，之后每次双击都把参数交给它后立即退出；WebView2 创建失败时直接退出、没有任何提示。Win11 上已复现。
- 窗口一律用 CPU 绘制页面（不用显卡），并关闭 WebView2 渲染进程代码完整性检查（安全软件注入未签名 DLL 时 WebView2 会结束自己）。
- 双击后先由启动守护把关（`guard.go`）：卡住的旧助手（20 秒没有窗口或 3 秒不响应）先结束；窗口 60 秒没打开或异常退出时换新的 WebView2 数据目录再试并记住；仍打不开就弹窗说明，点「确定」改用命令窗口连接 Codex（网站链接带来的 Key 自动带上）。进程管理器里打开时会短暂看到两个助手进程，窗口出现后只剩一个。
- WebView2 的错误原文写进启动记录（以前打印到不存在的标准输出后丢失）。
- 测试记录见 [Windows 助手一打开就闪退的复现与修复](../test-records/20261113-helper-start.md)。

## 1.1.13（2026-11-13）

- 内置生图工具 0.9.6：生图、修图时逐段报告进度（`[生图 分:秒] 内容`），卡住时工具自己停下并说明停在哪一步；Skill 让 Codex 把最新进度原样告诉用户。
- 助手自身行为不变（启动记录同 1.1.12）。Mac 版同步版本号，Mac 启动器与上一版源码相同。
- 测试记录见 [生图 0.9.6 进度汇报发布测试](../test-records/20261113-image-progress.md)。

## 1.1.12（2026-11-11）

- Windows 版每次启动写「启动记录」，用于排查部分 Win11 电脑双击后一闪就退出；见下文「闪退时看什么」。
- Mac 版改为在 Apple 芯片 Mac 上整体临时签名，修复经浏览器下载后双击提示“已损坏，无法打开”；内置生图工具 0.9.5（同样签名）。Windows 版只更新版本号与内置生图 0.9.5，行为不变。
- 测试记录见 [Mac 工具提示已损坏的复现与修复](../test-records/20261111-mac-damaged.md)。

## 1.1.11（2026-11-11）

- 内置生图工具 0.9.4：联网跟随 VPN 的系统代理（Windows 读取当前用户 Internet Settings），开着 VPN「系统代理」、网络只能经 VPN 到达时不再超时；连不上网时按 VPN 没运行、VPN 连不上、PAC 模式、没有系统代理给出指导，不再误报放行规则没有生效。
- 助手自身行为不变。1.1.8～1.1.10 已用于未合并的 Windows 启动排查候选（PR #4），为避免同号不同内容，本次正式版直接使用 1.1.11。
- 测试记录见 [生图 0.9.4 VPN 系统代理发布测试](../test-records/20261111-image-vpn-proxy.md)。

## 1.1.7（2026-11-10）

- 内置生图工具 0.9.3。旧版本和目标版本同时显示；缺少 Key 的旧安装同样显示升级按钮。
- 升级已有安装调用 `install --keep-key`，不要求新 Key、不做余额/密钥/模型网络检查，保留 Key 原样；没有 Key 也可先升级再补。
- 已有生图安装不自动读取剪贴板，防止升级时误导入编程密钥；主动粘贴或网站导入仍走新密钥检查。
- 测试记录见 [生图工具升级测试](../test-records/20261110-image-upgrade.md)，未执行的桌面和真实接口项目明确列出。

## 闪退时看什么（Windows）

1.1.14 起卡住的旧助手、WebView2 数据目录出问题都会自动处理；实在打不开会弹窗说明，并可改用命令窗口连接 Codex。仍需排查时：

1. 打开 `%LOCALAPPDATA%\UseGoodAI\QuickConnect\logs\启动记录.txt`（Win+R 粘贴文件夹路径）。每次启动重写（已有实例时追加），只有几行：
   - 没有这个文件：程序没能运行到第一行，多半被 Windows 拦下，看下面第 2 步。
   - 「窗口没有打开」「换新数据目录再试」：守护进程自动重试过；`[WebView2 Error]` 一行是 WebView2 的错误原文。
   - 「已结束卡住的助手」：之前打开的助手卡在后台或不响应，已自动结束。
   - 最后是「页面就绪」或「已记住」：窗口已正常打开。
2. Windows 自己的记录：「Windows 安全中心 → 应用和浏览器控制 → 智能应用控制」是否开启，以及「保护历史记录」有无拦截；「事件查看器 → Windows 日志 → 应用程序」里对应时间的错误（事件 1000 写着出错模块）。

## 行为

- **导入链接**：每次启动在 `HKCU\Software\Classes\usegoodai` 注册协议，命令为 `"<exe 路径>" "%1"`。单实例：助手已打开时，新链接转给原窗口并置前；未打开时随链接启动并处理。
- **连接流程**（粘贴和链接共用）：去空格、校验格式（`sk-` 开头，只含字母、数字、`-`、`_`）→ `GET https://api.usegoodai.com/v1/usage`（Bearer，10 秒）→ 写入 `%USERPROFILE%\.codex\config.toml` 和 `auth.json` → 关闭当前用户的 codex、chatgpt 进程 → 窗口内提示结果。密钥无效、停用、过期或额度用完，以及检查不了时都不写入。检查不了分三种提示：10 秒内没有回应（含连上后答复卡住）是“网络超时”，解析不了域名、连接被拒或 TLS 失败是“连不上”，其它 HTTP 状态、重定向或返回不是约定的 JSON 是“服务器暂时出错”并带状态码。
- 在 Codex 页签展开「手动粘贴 Key」，**输入框为空**时点「一键连接」：提示去网站「API 密钥」页点「一键导入」或复制密钥粘贴，并给出「打开中转站网站」按钮；已连接时提示开头是“当前已连接”。
- **密钥名称**：导入链接带 `name` 时，连接成功后记在 `%APPDATA%\UseGoodAI\QuickConnect\key-names.json`（只存密钥的 SHA-256 和名称，最多 20 条，不存密钥），状态卡把名称显示在遮挡后的密钥左侧；之后粘贴同一个密钥也显示。`/v1/usage` 不返回密钥名称和分组，手动粘贴的新密钥没有名称；分组要显示时由网站写进 `name`。
- **恢复官方登录**按钮悬停或获得焦点时显示「改回 OpenAI 官方账号登录」。
- **写入内容**与 `install/codex.ps1` 逐字节一致：`.bak.yyyyMMddHHmmss` 备份，UTF-8 无 BOM，先写临时文件再替换，失败时按备份回滚。
- **恢复官方登录**按 `install/codex-restore.ps1` 的规则清理配置并清空 `auth.json`。
- 密钥只在输入框完整显示，其它位置显示前 12 位 + `****` + 后 8 位，不写日志。

## Claude 桌面版（Windows）

切到「Claude」页签后，点「打开中转站 API 密钥页」到网站导入。粘贴 Key 时先点「手动粘贴 Key」，再点「一键连接」。1.2.3 检测官网 MSIX `Claude_pzs8sxrjxfjjc` 和微软商店 MSIX `AnthropicPBC.Claude_fnn82j28hfe8t`，旧的 `%LOCALAPPDATA%\AnthropicClaude` 安装不处理。

- **检测**：Windows 原生 API 查询当前用户已注册的两个官方包家族。未安装时显示下载入口；查询失败或同时检测到两个包且无法确定目标时显示检测失败，不写任何配置。未启动过的已注册应用也能定位；配置目录残留不代表已安装。
- **连接流程**：`/v1/usage` 检查密钥（同 Codex）→ `GET /v1/models` → 只留官方格式的 Fable、Opus、Sonnet、Haiku 模型（`^claude-(fable|opus|sonnet|haiku)-主版本(-次版本)?(-8位日期)?$`，同一版本有不带日期的就去掉带日期的；`claude-opus-5.5`、大小写不对、`[1m]`、`-thinking`、带前缀的一律丢弃，不改写），顺序 Fable、Opus、Sonnet、Haiku，同系列新版本在前，第一条是 Claude 的默认模型。一个都没有就提示换分组，不写入。
- **写入**（全部成功或全部不改，配置文件和 `_meta.json` 先做 `.bak.时间` 备份，其它字段和顺序保留）：
  - `deploymentMode: "3p"` 写进三份 `claude_desktop_config.json`：`%LOCALAPPDATA%\Claude-3p\`、`%LOCALAPPDATA%\Claude\`、`Packages\<实际注册的包家族>\LocalCache\Roaming\Claude\`。两种真实客户端均已在 Windows 11 ARM 重开并通过写入的配置向本地模拟网关发出启动请求；未单独确认三份模式配置的读取优先级。
  - `%LOCALAPPDATA%\Claude-3p\configLibrary\00000000-0000-4000-8000-00000000600d.json`：网关地址、Bearer、密钥、`modelDiscoveryEnabled: false`、`inferenceModels`。
  - `_meta.json`：登记 `UseGoodAI` 条目，`appliedId` 指向它；CC Switch 等其它条目保留不动。
- **关闭 Claude**：只结束同一登录会话中既有官方桌面版包身份、又从对应 WindowsApps 安装目录运行的 `claude.exe`，不会把独立 CLI 当成桌面版。
- **Claude Code CLI**：只查 `%USERPROFILE%\.local\bin\claude.exe` 和 `%APPDATA%\npm\claude.cmd`。找到且还没用这个密钥时，桌面版连接成功后自动写 `~/.claude/settings.json` 的 `env`（`ANTHROPIC_BASE_URL`、`ANTHROPIC_AUTH_TOKEN`，并去掉 `ANTHROPIC_API_KEY` 和模型覆盖变量），其它设置保留；没找到不提示。
- **恢复官方登录**：UseGoodAI 是当前生效的配置时，三份配置改回 `1p`；生效的是别家（如 CC Switch）时不动模式。然后从 `_meta.json` 去掉 UseGoodAI 条目（`appliedId` 交给下一条，没有就删除），删除含密钥的 UseGoodAI 配置文件，关闭 Claude。Claude Code CLI 指向 UseGoodAI 时，同时去掉 `env` 里的 `ANTHROPIC_BASE_URL` 和 `ANTHROPIC_AUTH_TOKEN`（先备份），指向别家的不动。

Codex 页没检测到 ChatGPT/Codex（没有 `Packages\OpenAI.*`，也没有 `.codex` 文件夹）时，同样显示下载按钮，官网下载打开 `https://chatgpt.com/download/`。QQ 卡片写明群文件有两个软件的安装包，点「群文件下载」会高亮 QQ 卡片并提示进群下载。

## 三个工具共用一个面板（Windows）

窗口默认打开 Codex。QQ 区上方有生图工具、国产模型和一键中文化三个入口。「检查更新」在页脚。进入生图工具或国产模型后，点「返回 Codex 接入」回到首页。未保存画图密钥时，生图页顶部的「打开中转站 API 密钥页」直接打开密钥页。

网站导入链接：停在生图工具时交给生图工具，其余情况切回 Codex 照常接入。生图状态只在窗口里，窗口关掉后再点链接仍按 Codex 处理，所以提示条要求导入完成前不关窗口。

### 生图工具

- **检测**：先用 `/v1/usage` 确认密钥可用，再查 `GET /v1/models`。列表里没有任何 `gpt-image` 开头的模型，判定为选错分组、不安装；有就安装。编程分组也带画图模型、画图分组也有其他画图模型，所以不按分组区分，能画就算对；接入 Codex 也不按模型拦截。
- **安装**：助手内附生图工具已发布的程序（见 [imagetool/README.md](imagetool/README.md)），运行前核对 SHA-256，解到 `%LOCALAPPDATA%\UseGoodAI\QuickConnect\image-tool\`，以 `CODEX_HOME=<目录> install` 运行、密钥从标准输入传入，与客户在终端里输入完全相同；不弹控制台窗口，不碰 Codex 配置、不关闭 Codex。失败时显示生图程序的「安装失败：」原因（密钥会被遮挡）。
- **状态**：读 `<CODEX_HOME 或 ~/.codex>\tools\usegoodai-imagines-tool\` 的 `install-manifest.json`、`api-key`、`key-source`。
- **升级**：状态按已安装版本与内置版本比较，缺 Key 时也显示旧版本和升级按钮。输入框留空直接升级程序，保留原 Key，不联网检查凭据；粘贴新 Key 才验证并替换。较新的安装保留、不降级。维护时改 `build.py` 的 `IMAGE_TOOL_RELEASE` 再打包。

### 国产模型导入

- **运行**：助手内附 `../install/codex-models.ps1`（见 [modelstool/README.md](modelstool/README.md)），在后台用 Windows PowerShell 以 `-NoProfile -NonInteractive -ExecutionPolicy Bypass` 运行，不弹控制台窗口；脚本路径和 `CODEX_HOME` 经环境变量传入，中文用户名和带引号的路径不用转义。输出要求 UTF-8，控制台不肯切换时按 GB18030 解码。脚本原样负责导入、移除和关闭 ChatGPT/Codex。
- **确认**：主按钮第一次点击变成「确认导入（会关闭 Codex）」，6 秒内再点才开始；「移除国产模型」同样两次确认。不需要密钥，所以这一页没有输入框。
- **状态**：数 `usegoodai-models.managed.json` 里非 `gpt-` 的条目，再看 `config.toml` 的 `model_catalog_json` 是否指向 `usegoodai-models.json`。重新连接 Codex 会重写 `config.toml`（只保留 `[windows]` 沙箱设置），导入的模型随之失效，状态显示「需重新导入」。
- **升级**：国产模型脚本只在 `codex-domestic-models/` 维护，按那边流程同步到 `install/` 和发布目录后重新运行 `build.py`；打包时核对内附脚本与发布副本除 BOM 外逐字节一致。

Mac 版助手通过终端接入 Codex，生图和国产模型各用独立的 `.app`。

## 网站一键导入

```text
usegoodai://import?v=2&app=image&key=<URL 编码>&name=<URL 编码，可选>
usegoodai://import?v=2&app=codex&key=<URL 编码>&name=<URL 编码，可选>
usegoodai://import?v=1&app=claude&key=<URL 编码>&name=<URL 编码，可选>
```

新版助手从 Windows 1.1.19、Mac 1.1.15 起支持明确的画图和编程目标。Windows 的画图链接会进入生图工具页，显示导入结果和当前状态，连点时合并排队中或正在处理的相同链接。Mac 将画图链接交给独立的「2.UseGoodAI生图工具」。如果接收窗口尚未打开，会尝试打开同目录中的第二个 App。仅下载助手时，请从合集打开生图 App 后再点导入。

旧网站的 `v=1&app=codex` 同时用于画图和编程。Windows 收到时若已在生图页，按生图处理，其余情况先选目标。Mac 在生图窗口等待密钥时直接交接，否则先选目标。取消时不写入密钥。

网站改动在 Sub2API 完成。修改 `frontend/src/features/brand/config.ts` 的 `ImportApp`、`importAppForGroup`、`canQuickImport` 和 `buildQuickConnectLink`。以正式环境配置的专用画图分组 ID 判定画图用途，编程分组走 Codex，Anthropic 继续走 Claude。允许生图的编程分组仍走 Codex。沿用已有的分组 ID 和 API，正式切换链接前要核对并配置实际分组 ID。

「API 密钥」页和首页「快速开始」共用以上规则，保留原有分组可见性约束并让已配置的画图分组可导入。`CodexImportButton.vue` 的两种按钮和首页提示跟随目标显示。首页自动创建编程测试 Key 时，只选规则判为 Codex 的分组。用 `URLSearchParams` 编码每个参数，`name` 可省略。链接允许路径末尾多一个斜杠，重复参数、地址参数和未知参数会被拒绝。

先发布新版助手，再切网站链接。旧助手会提示下载新版，Claude 沿用已有链接。上线前用两个入口分别验证单击、快速连点、完成后再点，检查生图工具的 Key 已更新且 Codex 的 `auth.json` 字节一致。

## Mac 版

`.app` 结构：`Contents/MacOS/launcher`（[macapp/](macapp/)，Go + Cocoa）、`Contents/Resources/run.command`（[macapp/run.command](macapp/run.command)）、`Contents/Resources/install.sh`（即 `../install/codex.sh`）。`Info.plist` 用 `CFBundleURLTypes` 登记 `usegoodai` 链接，第一次双击或放进「应用程序」后系统即可把链接交给它。

- **双击**：行为不变，终端运行 `install.sh --from-app`，读剪贴板里的 `sk-` 密钥。
- **导入链接**：启动器用 `ParseImportLink` 检查链接，不合格时弹出与 Windows 相同的提示，不打开终端。合格时在 `~/Library/Caches/com.usegoodai.codex-config/` 下建只有本人可读的命名管道，打开终端运行 `run.command --link <管道路径>`，再把密钥写进管道。`run.command` 读出后以 `USEGOODAI_KEY` 环境变量运行 `install.sh`（不带 `--from-app`，不读剪贴板）。密钥不进命令行参数、终端命令历史和日志，终端只显示 `name` 和遮挡后的密钥。之后的密钥检查、写入配置、关闭 Codex、提示结果都沿用 `codex.sh`。
- **助手已打开 / 未打开**：未打开时系统随链接启动它；还开着时链接直接交给正在运行的启动器。启动器处理完自动退出。
- **只允许一个终端窗口配置**：`run.command` 运行 `install.sh` 期间持有锁 `run.lock`（目录内记录进程号），脚本结束、窗口关闭都会释放，窗口异常消失留下的锁会被下一次自动清理。持锁期间再点导入链接或双击，启动器把终端调到前面并提示「另一个快速接入助手窗口正在配置 Codex……」，不交出新密钥；即使绕过启动器直接运行第二个 `run.command`，它也会拒绝。结束后停在「按回车结束」的窗口不占锁。
- 启动器等终端取密钥最多 5 分钟（含第一次「允许控制终端」的授权），超时删除管道；终端晚开时提示「没有收到网页传来的密钥」。

Mac 启动器用到 Apple 的系统接口，Linux 上编译不了，由仓库根目录的 `.github/workflows/mac-quick-connect.yml` 在 GitHub 的 Apple 芯片 macOS 机器上测试和打包，触发方法见 [../desktop/README.md](../desktop/README.md)。

## 构建

由 `../desktop/build.py` 统一调用，生成编号成品和网站下载文件（Mac 启动器的来源见 [../desktop/README.md](../desktop/README.md)）：

```bash
cd ../desktop && python3 build.py --mac-launcher <Actions 产物里的 Contents/MacOS/launcher>
```

只构建 exe：`python3 build.py [输出路径]`。Go 模块、缓存和临时文件都放在本目录 `.work/`（不进 Git）；`rsrc_windows_amd64.syso`（图标、清单、文件属性）每次构建重新生成。

版本号在 `connect/product.go`：Windows 用 `Version`，同时写入 exe 文件属性和窗口底部；Mac 用 `MacVersion`，`../desktop/build.py` 的 Mac 版本号必须与它一致。只改一个系统时保留另一系统的原版本和成品。每次给用户的新版本都要加版本号，Bundle 标识沿用 `com.usegoodai.codex-config`，让 Mac 的终端控制权限延续。

## 测试

```bash
W=$PWD/.work
env GOPATH=$W/go-path GOCACHE=$W/go-cache TMPDIR=$W/tmp GOTOOLCHAIN=local GOFLAGS=-modcacherw go test ./...
```

覆盖链接解析、密钥遮挡、`/v1/usage` 各种返回（本地假服务器）、写入结果与 `codex.ps1` 一致、备份命名与回滚、恢复结果与 `codex-restore.ps1` 一致、状态读取、关闭进程的选择、协议注册命令，以及构建后 exe 的架构、大小、图标和文件属性。与 PowerShell 脚本的对照测试需要 `../codex-domestic-models/.dev-tools/pwsh/pwsh`，没有时跳过。

`macapp/` 的测试（Linux 和 Actions 的 Mac 机器都运行，用上面同一条命令）用真实的 `run.command` 和记录参数的假 `install.sh`：逐条读取 `test-link.html` 里的每一种链接（带和不带 `name`），检查合格链接的密钥只以 `USEGOODAI_KEY` 到达 `install.sh`、不出现在终端命令行、进程参数和终端输出里、不读剪贴板，不合格链接给出与 Windows 相同的提示且不开终端；还覆盖双击仍带 `--from-app`、退出码提示、已有窗口在配置时链接和双击都被拒绝、两次快速点击、绕过启动器的第二个窗口、遗留锁的清理、终端没取密钥时的超时和终端打不开的提示。`macapp/smoke_test.sh` 只在 Mac 上运行：确认系统把 `usegoodai://` 交给打出的 `.app`，并实际打开几种链接，检查弹出的提示和启动器自动退出。

`test-link.html` 是本地测试页：填入密钥，生成正常、多斜杠、缺密钥、版本过高、其它工具、带地址参数等链接，在装好助手的 Windows 或 Mac 上点击测试。它不发布到文档站。
