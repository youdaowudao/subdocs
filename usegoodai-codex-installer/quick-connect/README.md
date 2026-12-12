# UseGoodAI中转快速接入助手

独立开发分支里的 Windows 1.3.1 和 Apple 芯片 Mac 1.2.0 共用批量接入窗口。Windows 保留单项工具页，Mac 将原来三个 App 合并成一个。两端都支持网站单项导入和手动粘贴密钥。正式网站的批量取密钥页由主站项目独立接入，当前仓库提供[交接实现和模拟验收](../../tests/auto-connect/README.md)。

- 两端新装均复用生图工具 0.10.13。已安装且程序完好时，接入只更新专用密钥和必要的来源标记，升级单独处理。Windows 使用生图页的升级按钮，Mac 在检测到旧版时在生图行显示「更新」。
- Windows 1.3.1 修复了主窗口无法启动时备用命令窗口不停要求输入密钥的问题。命令窗口使用自己的键盘与屏幕，只有本次明确指定的 Codex 链接会预填密钥。
- Windows 在首页点「一键接入」。有待接项目时自动显示小窗，主动关闭后同样的待接列表不再反复弹出。开发入口在 `main_windows.go`、`app_windows.go` 和 `frontend/app.js`。
- Mac 直接打开同一个小窗。入口在 [macapp/](macapp/)，用 Wails 和系统 WebKit 展示界面，接入时无需请求控制终端。
- 共同代码在 [connect/batch.go](connect/batch.go)、[connect/handoff.go](connect/handoff.go) 和 [frontend/quick.js](frontend/quick.js)。Windows 使用 WebView2，缺少运行时时沿用原有安装提示。

下列版本记录描述各版本当时的行为。本分支的操作规则见[接入流程](#接入流程)。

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

## 接入流程

1. 打开小窗只读本机默认配置。能接入就预勾，已读到生效的 UseGoodAI 配置和完整密钥才取消预勾。未安装的外部客户端保留下载入口。生图工具随助手提供，首次接 Codex 或只缺生图时都预勾生图。
2. 点「接入」后按选择处理。指定密钥优先，其次使用该项目已有的 UseGoodAI 密钥。仅对仍缺密钥的项目打开一次网站。在小窗里按行粘贴也可完成。当前窗口收到重复网站链接时，读回同一份配置就不再重复关程序和写文件。其他行继续等待。
3. 有完整密钥就写入。余额不足、额度用完、IP 受限、断网和服务异常只显示原因。明确指定已停用、已过期或已删除的密钥也按指定写入，当前进程记住已明确拒绝的密钥摘要，后续自动复用跳过它。手动粘贴与网站指定的密钥接受 16 到 128 位英文字母、数字、下划线和连字符。空、掩码和格式有误的输入不覆盖原配置。
4. 每项写完读回，原处显示成功、部分完成或失败。重试保留已完成的项，不自动重开客户端。国产模型与 Codex 同时勾选时等 Codex 成功后再写模型目录。

### Codex

- 只改默认的 `~/.codex/config.toml` 和 `auth.json`。沿用备份、临时文件替换及失败回退。关闭客户端后写入，核对实际模型供应商、地址和密钥。重新接入会移除 `model_catalog_json`，需要国产模型时可再次导入。
- Windows 启动会注册 `HKCU\Software\Classes\usegoodai`，已开的实例接收新链接。网站有提供名称时，状态卡按密钥摘要在 `%APPDATA%\UseGoodAI\QuickConnect\key-names.json` 查找名称，最多 20 条。密钥在状态卡中遮挡，不写日志。
- Windows 手动输入留在 Codex 页。「恢复官方登录」按原有规则清理配置和 `auth.json`。

## Claude 桌面版（Windows）

小窗合并处理 Claude 桌面版和 Claude Code。单项入口在「Claude」页的「网站密钥页 ↗」和「手动粘贴 Key」。两个客户端装了哪个就接哪个。都安装时写同一把密钥，独立核对配置。一个失败就显示原因，已完成的另一个在读回一致时保留。

- 桌面版沿用官网包 `Claude_pzs8sxrjxfjjc` 和商店包 `AnthropicPBC.Claude_fnn82j28hfe8t` 的安装检测。仅关闭当前登录会话中的官方桌面进程。
- 用 `GET /v1/models` 获取 Claude 模型。可用列表按 Fable、Opus、Sonnet、Haiku 排序，保留官方格式的 ID。列表为空时清除旧的 `inferenceModels`，开启 `modelDiscoveryEnabled`，让桌面版重开后自行发现模型。接口已经返回明确限制时直接保留原因，不再查询余额。
- 在 `%LOCALAPPDATA%` 下面的 `Claude-3p`、`Claude` 和实际包的 `LocalCache\Roaming\Claude` 配置中写入 `deploymentMode`。在 `Claude-3p\configLibrary` 维护 UseGoodAI 网关条目、密钥和 `_meta.json` 指针，保留无关条目。每份文件都要能读回。
- CLI 检测 `%USERPROFILE%\.local\bin\claude.exe` 和 `%APPDATA%\npm\claude.cmd`。修改 `~/.claude/settings.json` 的 `env`，写入 `ANTHROPIC_BASE_URL` 与 `ANTHROPIC_AUTH_TOKEN`，清理会覆盖接入的密钥和模型设置。恢复时保留用户的无关配置。

## Antigravity

Windows 通过当前用户网关变量接入，Mac 的 App 和 CLI 共用 `~/.gemini/config/config.json`。模型查询失败仍写网关，移除旧列表。Mac 在旧助手的 App 和终端配置中查找可迁移的本地密钥。旧配置只能用于本次写入，不能代替原生文件读回。

恢复目标以首次接入前保存的配置为准。Mac 会暂时停用启动文件里可识别的网关赋值，恢复时还原原文。受管理的配置或无法安全修改的文件会给出原因。登录会话的临时变量逐次另存到权限为 600 的文件，清除失败会回退持久配置并提示重启。恢复只恢复持久设置，窗口或终端会说明临时变量备份位置。

## 三个工具共用一个面板（Windows）

窗口默认打开 Codex。QQ 区上方有生图工具、国产模型和一键中文化三个入口。「检查更新」在页脚。进入生图工具或国产模型后，点「返回 Codex 接入」回到首页。未保存画图密钥时，生图页顶部的「打开中转站 API 密钥页」直接打开密钥页。

### 生图工具

首次安装复用[内置程序](imagetool/README.md)，校验哈希并从标准输入传入密钥。后续接入只更新默认 `.codex/tools/usegoodai-imagines-tool/` 中的专用 `api-key` 和必要的来源标记与清单校验值，不迁移历史。原来共用编程密钥的需要改为独立画图密钥。程序丢失时先修复，无法识别安装记录时报告失败。程序存在且能读到刚写入的专用密钥才算完成。

Windows 生图工具页保留独立升级入口。输入框留空时保留旧密钥，较新的版本不降级。内置版本由 `build.py` 的 `IMAGE_TOOL_RELEASE` 选择。

### 国产模型导入

- **运行**：助手内附 `../install/codex-models.ps1`（见 [modelstool/README.md](modelstool/README.md)），在后台用 Windows PowerShell 以 `-NoProfile -NonInteractive -ExecutionPolicy Bypass` 运行，不弹控制台窗口；脚本路径和 `CODEX_HOME` 经环境变量传入，中文用户名和带引号的路径不用转义。输出要求 UTF-8，控制台不肯切换时按 GB18030 解码。脚本原样负责导入、移除和关闭 ChatGPT/Codex。
- **确认**：主按钮第一次点击变成「确认导入（会关闭 Codex）」，6 秒内再点才开始；「移除国产模型」同样两次确认。不需要密钥，所以这一页没有输入框。
- **状态**：数 `usegoodai-models.managed.json` 里非 `gpt-` 的条目，再看 `config.toml` 的 `model_catalog_json` 是否指向 `usegoodai-models.json`。重新连接 Codex 会重写 `config.toml`（只保留 `[windows]` 沙箱设置），导入的模型随之失效，状态显示「需重新导入」。
- **升级**：国产模型脚本只在 `codex-domestic-models/` 维护，按那边流程同步到 `install/` 和发布目录后重新运行 `build.py`；打包时核对内附脚本与发布副本除 BOM 外逐字节一致。

## 网站一键导入

旧协议仍只接受 `v`、`app`、`key`、可选的 `name`，不允许额外参数、重复参数或传入网关地址。`v=2` 明确指定 `codex`、`image`、`claude` 或 `antigravity`。旧的 `v=1&app=codex` 需要区分画图和编程。`v=1&app=claude` 保持兼容。Mac 不接收 Claude 配置。

助手缺密钥才短时查询 `/auto-connect.json`。只有正确的 JSON 版本标记才使用批量页。没有标记时打开 `/keys`，用户在网站选对应项。网站交回一项只处理这一项，额外指定另一软件也不会清空仍在等的行。网站不可达时保留本机已完成的结果与未接项，支持粘贴或从已打开的网页接收密钥。[网站与客户端交接](../../tests/auto-connect/README.md)列出字段、验证范围和上站前待办。

## Mac 版

`Contents/MacOS/launcher` 直接展示窗口并接收 `usegoodai://`。窗口就绪前的链接先排队。`Contents/Resources` 放 `antigravity.sh` 和 `codex-models.sh`，由助手在后台运行。Codex 和生图走共享 Go 写入器。点击「完成」刷新小窗，点系统关闭按钮退出。

## 构建和测试

按[打包说明](../desktop/README.md)组装。同一候选的版本号见 `connect/product.go`，Mac 另与 `../desktop/build.py` 校验一致。实际下载的程序与签名 ZIP 要单独验收。

```bash
go test -count=1 ./connect ./macapp .
go vet ./connect ./macapp .
```

单元测试使用本地模拟服务和临时目录，不依赖真实账号。`test-link.html` 只用合成密钥试验单项链接。桌面验收还要核对真实前台、按钮、原生协议回调和实际文件，详见[验收入口](../../tests/auto-connect/README.md)。
