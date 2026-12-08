# Windows 接入助手 1.2.10 发布前验收

候选提交 `1501d56351c0ed005869d067d97ec44910cd6576`，基于正式主线 `9c4a28bca57a26d0340820af5b383d64c172b17b`。正式站下载清单已核实为 1.2.9。

## 改动范围

- Codex、Claude、Antigravity 各用同一张卡显示接入指引或当前状态。已接入时显示勾选标记、密钥名和打码 Key。点「手动粘贴 Key」展开输入，继续使用原有剪贴板读取、密钥校验、网站导入与连接逻辑。
- Codex 的生图、国产模型和中文化卡片只显示名称与状态。前两张并排，中文化占下一行，保留原字号与点击面积。生图和国产模型子页保留主按钮、安装、更新、导入与移除流程，删去重复说明。
- 三个页签在页脚检查更新。状态反馈及标题行右侧的下载、校验、重启沿用原流程。点 QQ 群号复制并短暂显示「已复制」。「打开中转站网站」在底部，QQ群仍提示群文件有 ChatGPT、Claude 安装包。
- Windows EXE、更新清单、合集、下载名、教程和集成测试已同步。Mac 版本和合集内 Mac 文件、权限保持一致。无需配置、数据迁移或额外启用。

## 成品

| 文件 | 版本或下载名 | SHA-256 |
| --- | --- | --- |
| Windows x64 EXE | 1.2.10，20,817,920 字节 | `e3ce3b78e654ef40a66f11fb7f74b0cecaddf03983d552ccafc9bae110bbccf1` |
| 工具合集 ZIP | `中转站快速导入工具_20261208-1902.zip` | `6104cca72b5b69249d75e3818f04c6657d9bd730c9ce98526d313da050f846b0` |
| 独立 Mac 助手 ZIP | 1.1.20 | `eda59f487f15e26da47bab277c24a9bc3812e5af554f6972173aba880de06ea8` |
| 回退 Windows x64 EXE | 1.2.9 | `ccc7aacb84ce3c36847b57e476c343db91d8af504e4a7bffc3743a288d185c06` |
| 回退工具合集 ZIP | `中转站快速导入工具_20261207-1750.zip` | `eabb3b947a1b02878acea6c9402e5fb7b3fe084ab78e8309ee5d64529acc3178` |

从正式域名下载 1.2.9 EXE 与合集，和两个回退文件逐字节一致。原回退 1.2.8 的两件成品已移到 `下载成品/历史成品/20261208/`，按旧下载时间命名。解包验证只更换了 Windows EXE 和 Windows 说明。说明第 2 步新增展开手动输入的操作。第 3 步新增从生图页直接打开中转站 API 密钥页的步骤。与 AGENTS.md Windows 原文的完整差异见本机验收目录的 `windows-instructions-vs-agents.diff`。

## 本地检查和审查

- Go 4 个包通过，含候选 EXE 版本资源核对。Node 156 项通过，本机无 PowerShell 的 7 项跳过。Chromium 在 404×651 客户区模拟 100%、125%、150% 的像素比，三个页签接入前后、两个子页和手动展开共 27 次均无滚动条。脚本用合成状态检查 Key 打码、剪贴板、手动空输入、连接成功收起及复制群号。VitePress 构建通过，核对了四个教程的按钮文字及站点输出中的 EXE 与 ZIP。
- 使用本机 `codex review`，模型为 `gpt-6.2-sol`，推理等级 `xhigh`。首个进程在复现问题后收到 SIGTERM，同一轮通过该命令补跑并取得最终结果。修复了隐藏输入框读取旧剪贴板、无关工具完成时清空手动输入，以及重复运行布局测试时复用旧配置。Windows 更新与布局探针改用隔离的 `USERPROFILE\.codex`，并把所需合成配置夹具传入 x64 来宾。最后一次推送只更改了 Claude 布局探针的本地变量名，避免与点加载模块的 `-Library` 参数冲突。推送前比对 EXE 与 ZIP 的 SHA-256，二者均与 `d8269dc` 完全一致。原生截图发现生图提示和页脚的同名入口后，按确认将紫色提示的按钮改为「打开中转站 API 密钥页」，复用 `OpenAPIKeys()` 并重新打包。Node 与 Chromium 用例分别点击生图提示和页脚，验证调用密钥页和首页。此处按确认记录补验，沿用原有审查轮次。

## Actions

- 三项发布门禁均通过，分别是 Mac 国产模型导入门禁、国产模型导入回归和发布文件检查。 [同提交工具发布门禁](https://github.com/youdaowudao/subdocs/actions/runs/48037061901)
- Windows 11 Enterprise ARM64 26200（x64 转译，PowerShell 5.1.26100.9974）完整助手回归通过。实际打开发布 EXE，验证单实例、网站链接导入、旧稳定版交接、生图更新和画图 Key 隔离、原生窗口导入 10 个国产模型。更新夹具覆盖检查中、最新版、失败原因、有新版、损坏文件拒绝、重启、从旧启动器再次打开和实际 Codex 认证文件哈希保持。 [Windows 11 ARM 助手回归](https://github.com/youdaowudao/subdocs/actions/runs/48037061891) · [更新截图和记录](https://github.com/youdaowudao/subdocs/actions/runs/48037061891/artifacts/16157816641)
- 同一实际成品截图核对 Codex、Claude、Antigravity 未接入首屏、生图与国产模型子页，以及 Codex、Claude 已接入首屏，均无滚动。已接入状态来自隔离的合成配置。点群号后读回剪贴板的 1020015031 并截图确认「已复制」。中文化入口实际打开 PowerShell，缺官方 App 时保留错误窗口，再关闭并恢复助手可用。生图未保存 Key 的截图为 `first-screen-image.png`，顶部「打开中转站 API 密钥页」，左下角「打开中转站网站」。 [Windows 11 ARM 首屏截图](https://github.com/youdaowudao/subdocs/actions/runs/48037061891/artifacts/16156403387)

- Windows Antigravity 实际打开同源码的本地模拟服务夹具。手动入口展开、输入并接入、网站协议导入、命令行接入和恢复通过。第一轮测试超时，失败截图中的 WSL 安装提示遮住了助手，第二轮在同一提交通过。 [Antigravity 原生入口复测](https://github.com/youdaowudao/subdocs/actions/runs/48037061969/attempts/2) · [通过截图](https://github.com/youdaowudao/subdocs/actions/runs/48037061969/artifacts/16155594984)
- Windows 11 ARM 的发布 EXE 启动稳妥性单独复测通过。 [实际启动与截图](https://github.com/youdaowudao/subdocs/actions/runs/48037061913)

- Windows 10 Enterprise x64 19045 和 Windows 11 Enterprise Evaluation x64 26300 实际桌面通过，PowerShell 分别为 5.1.19041.3803 和 5.1.26100.9444。两份来宾报告的源码提交和 EXE 哈希均核对一致。三个接入页签、生图与国产模型子页和重新打开后的 Codex 已接入首屏均通过无滚动检查，实测群号复制和中文化缺官方 App 的路径。 [Win10/Win11 x64 验收](https://github.com/youdaowudao/subdocs/actions/runs/48037115164) · [Win10 截图](https://github.com/youdaowudao/subdocs/actions/runs/48037115164/artifacts/16158160721) · [Win11 x64 截图](https://github.com/youdaowudao/subdocs/actions/runs/48037115164/artifacts/16156159758)
- Antigravity App 三平台候选实测与 Mac 助手构建通过。 [三平台实测](https://github.com/youdaowudao/subdocs/actions/runs/48037061800) · [Mac 助手打包](https://github.com/youdaowudao/subdocs/actions/runs/48037177658)

- 同一提交的生图原生升级四个平台检查通过。首次调度中的 Apple 芯片任务一直等待运行器，采用同一 SHA 手动触发的完整运行作为证据。 [原生升级补测](https://github.com/youdaowudao/subdocs/actions/runs/48041364193)

- Apple 芯片 macOS 15.8.2 的既有验收通过，覆盖签名完整性和首次打开时未出现「已损坏」。重新签名后的两个 ZIP 与候选逐字节一致，四份截图均显示系统无法验证开发者的提示。「仍要打开」放行后启动属于新增验收范围，历史版本未覆盖，目前正在测试，尚未验证。 [Mac 签名与首次打开](https://github.com/youdaowudao/subdocs/actions/runs/48041358458/attempts/1) · [Mac 截图与报告](https://github.com/youdaowudao/subdocs/actions/runs/48041358458/artifacts/16160466000)
- 首次 Mac 打包与首次 Mac 签名的工作流页面均报失败。两个作业均在分配运行器和执行步骤前结束，作业结论为 `cancelled`，GitHub 没有提供更详细的取消原因。同一候选提交的手动打包通过，签名工作流生成了签名与首次拦截证据。 [首次 Mac 打包](https://github.com/youdaowudao/subdocs/actions/runs/48037061835) · [首次 Mac 签名](https://github.com/youdaowudao/subdocs/actions/runs/48037061844/attempts/1)

- 11 月记录分别保留了修复「已损坏」的复现证据和放行后启动未覆盖的说明。12 月的 1.2.9 记录范围相同。 [11 月 Mac 签名验收](https://github.com/youdaowudao/subdocs/actions/runs/42970537464) · [1.2.9 原始证据](https://github.com/youdaowudao/subdocs/actions/runs/47784215712/artifacts/16044017819)
- Mac 新增验收继续在 `actions-test` 单独运行，使用与冻结候选 `1501d56` 相同的 ZIP。通过条件为「仍要打开」截图、目标成品的 `run.command` shell 进程和前台 Terminal 窗口。探针变更留待单独验收和合并。 [新增验收运行](https://github.com/youdaowudao/subdocs/actions/runs/48058325971)

## 验证范围

- Windows 实机使用运行器默认显示缩放。125% 和 150% 只在 Chromium 中模拟。中文化覆盖入口、控制台和缺官方 App 的失败路径，完整中文化成功流程未重测。接入测试使用合成密钥与本机模拟服务，线上真实鉴权、计费、上游回复未验证。

## 分支与回收

- `1501d56` 为冻结成品及原范围 Actions 的验收提交。验收记录在 `helper-1.2.10` 的独立工作树单独提交。主工作目录在干净的 `main`，与 `origin/main` 一致，尚未合并或推送候选。`actions-test` 正在进行独立的 Mac 放行后启动补测。定稿时正式站下载仍为 1.2.9。
- 回收下载核对副本、任务生成的本地 EXE 与中间嵌入副本、两次站点构建目录、浏览器临时目录和重复诊断资料，`du` 合计约 393 MiB，收尾时 `df` 可用约 368 MiB。成品、回退归档、必要截图和共享 Go 缓存保留。本轮未调整 `AGENTS.md`。根目录 `CHANGELOG.md` 仅保留本机。
