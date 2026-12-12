# 国产模型导入 1.0.4 与 Windows 助手 1.2.11 发布前验收

2026-12-12。发布成品固定于 `f5e3b4b09a0a1e055826d903237af48a9ed88c66`。后续补充桌面测试、教程与记录。只在 `actions-test` 验收，正式发布由用户推送本地 `main` 触发。

## 变更与升级

- Codex 0.177.3 官方内置目录新增 `gpt-6.3-astra`。Windows 助手在「国产模型」页说明首次导入和重新导入的作用。Mac 第三个 App、Windows 内嵌脚本和独立命令使用同一版本。10 个国产模型及模型分组沿用原设置。
- 修复 macOS 和 Linux 遇到新推理档位停止导入的问题。旧目录由本工具管理、首次补入 6.3、原桌面档位与 1.0.3 完整默认序列逐项相同且新模型支持时，补入 `persistent`。手工填写完全相同序列也会命中。自选子集、重排或扩展项不触发这项补写，继续按原逻辑合并国产模型档位。
- 保留默认模型、接口和 Key，不需要后台配置或数据迁移。已有导入用户更新后须重新导入，重开 Codex 后新建任务。升级前先结束运行中的任务。

## 冻结成品

| 文件 | SHA-256 |
| --- | --- |
| 中转站快速导入工具_20261212-1319.zip | `4d41986c9e56624f8be678e4524b285c321e6708d6451b236541b2e504efd616` |
| Windows x64 1.2.11 | `589bc85eb79ac8bd04a44f8688e8e0ab1239beeb10eac19340d1efd76296ded2` |
| 独立 Mac 助手 1.1.20（沿用） | `eda59f487f15e26da47bab277c24a9bc3812e5af554f6972173aba880de06ea8` |
| codex-models.sh | `d30cfa2da6f1fb8609f2fc2a009cc4f31b47884d3db3c8e919efb6bda0eeb318` |
| codex-models.ps1（内嵌、源码、上层，含 BOM） | `e9ca4d04a134a1e84005d2897e6aedee5389ea82717f76408b3da21bb03de85a` |
| codex-models.ps1（站点，无 BOM） | `0151a696fc6a73dbaf683c32b1611e93b9cd381d97ac4e86651742d4724d54f0` |
| previous 合集 20261208-1902 | `6104cca72b5b69249d75e3818f04c6657d9bd730c9ce98526d313da050f846b0` |
| previous Windows 1.2.10 | `e3ce3b78e654ef40a66f11fb7f74b0cecaddf03983d552ccafc9bae110bbccf1` |

逐项比较了上一版和本次 ZIP 的文件名、权限、内容。只有 Windows EXE 和第三个 Mac App 的版本、启动器、脚本和签名变化。合集内 EXE 与独立下载和清单一致，第三个 App 的安装脚本与三处 Shell 脚本逐字节相同。previous 保留上一版原文件，下载名随包轮换。

[测试站](https://e66e6c77.subdocs.pages.dev/codex-models)的教程已显示新入口和 **6.3 Astra**。下载清单、两份脚本、EXE、合集及 previous 两个文件与本地逐字节一致，响应头中的中文文件名正确。此处核对的是测试分支预览。

## 兼容与回归

- [签名成品的三项门禁](https://github.com/youdaowudao/subdocs/actions/runs/48931062721)与[补充桌面测试后的门禁](https://github.com/youdaowudao/subdocs/actions/runs/48931470292)均通过。官方后端 0.162.1、0.165.0 按两种脚本、无缓存、旧缓存、覆盖 1.0.3、重复导入共 16 组通过。回归后端更新至 0.177.3，未增加必需检查。
- 本地导入 55 项、站点 Node 测试 164 项和助手 Go 测试 4 个包通过。覆盖重复导入、卸载、失败回滚、配置保留及缓存合并。Chromium 模拟 404 × 651 视口和 1、1.25、1.5 设备像素比共 33 个界面状态，不代表系统缩放实测。
- Linux 从站点脚本导入，官方 CLI 0.177.3 通过本机模拟接口完成 14 个文件任务。6.3 Astra 的 low、persistent，两个 6.2 及 10 个国产模型均收到预期模型 ID。选择 persistent 时该 CLI 的测试请求体中 `reasoning.effort` 为 `disabled`，本次验证目录、选择和请求路由，不据此判断上游持续推理行为。
- [Apple 芯片签名](https://github.com/youdaowudao/subdocs/actions/runs/48930378154)后替换合集，再次[签名比对和隔离标记首次打开](https://github.com/youdaowudao/subdocs/actions/runs/48931062731)两份 ZIP 均逐字节相同。macOS 15.8.3 arm64 上四个 App 签名有效。模拟浏览器隔离标记时，看到开发者验证提示，未见“已损坏”。未完成新用户在系统设置点「仍要打开」后的管理员认证。
- Mac 门禁使用官方 ChatGPT 26.1209.22210 内置 Codex 0.177.1，系统 sh、Bash 3.2、JXA、自动发现、命令行入口、HTTP 管道、导入和卸载、失败保护和第三个 App 内安装脚本共 10 项通过。

## 桌面实测

- 在同一份签名合集的无下载隔离标记副本打开第三个 Mac App。系统询问控制 Terminal 时点击 Allow，截图中前台终端正在执行该 App 内的 `run.command`，有导入结果与 6.3 提示。本轮未使用脚本兜底。从官方 App 主窗口打开菜单，选择 **6.3 Astra** 后新建任务，模拟接口收到两次 `gpt-6.3-astra`。界面显示完成，读取实际任务文件并核对内容。退出后重开、新建对话仍选中 6.3 Astra Light。[Mac 桌面截图和报告](https://github.com/youdaowudao/subdocs/actions/runs/48937310906/artifacts/16600372596)
- [Windows 11 ARM64 助手回归](https://github.com/youdaowudao/subdocs/actions/runs/48931470388)通过。26200 桌面，x64 转译，系统 PowerShell 5.1。实际点击「国产模型 → 导入国产模型 → 确认导入」，回到主界面后重新打开国产模型页，核对数量及更新提示，再点「重新导入国产模型」并确认。两次导入后目录哈希、配置和合成认证一致。无 Codex 软件时，主界面显示安装提醒及导入结果，底部可滚动。[首次导入页](https://github.com/youdaowudao/subdocs/actions/runs/48931470388/artifacts/16598840993) · [成功、重新导入、内嵌脚本哈希](https://github.com/youdaowudao/subdocs/actions/runs/48931470388/artifacts/16598840996)
- [上一轮助手回归](https://github.com/youdaowudao/subdocs/actions/runs/48931062738)的画图链接冷启动和布局超时，布局失败截图可见 WSL 弹窗遮挡。同一 EXE 复测两项均通过。已核对[启动稳定性](https://github.com/youdaowudao/subdocs/actions/runs/48930378246)、[生图升级](https://github.com/youdaowudao/subdocs/actions/runs/48930378240)和 [Antigravity 回归](https://github.com/youdaowudao/subdocs/actions/runs/48931470353)的运行结果。这些检查各自只覆盖对应功能。
- 原生 [Windows 10 x64](https://github.com/youdaowudao/subdocs/actions/runs/48931062869/artifacts/16598940143) 与 [Windows 11 x64](https://github.com/youdaowudao/subdocs/actions/runs/48931062869/artifacts/16598019866) 来宾桌面均通过布局检查。截图确认助手 1.2.11 国产模型页上按钮和 6.3 提示完整。此处只验界面，没有在 x64 来宾上运行官方 Codex 文件任务。
- Windows 11 ARM64 安装官方 ChatGPT 26.1209.2770.0（Store 签名，内置 Codex 0.177.1），从合集解出 x64 助手并确认与独立 EXE 一致。用中文及空格路径验证导入和重复导入后，测试程序将生成的配置复制给官方客户端，沿用目录的绝对路径，单独配置模拟接口、假 Key 与任务工作区写入权限。此项分步验证助手和客户端交接。
- Windows 首次测试因 PowerShell 模块加载失败退出。后续两轮遇到窗口遮挡或菜单收起，一轮遇到推理浮层挡住输入框。已隔离 PowerShell 模块路径、复用前台输入进程并在选择模型后按 Esc。[一次已回复但文件写入失败的报告](https://github.com/youdaowudao/subdocs/actions/runs/48934445139/artifacts/16600045160)显示 Access is denied。配置保留测试仍校验原 approval_policy，后续独立文件任务用 workspace-write、on-request 和 Windows unelevated 沙箱，均未更改安装器权限逻辑。
- [Windows 实际文件任务](https://github.com/youdaowudao/subdocs/actions/runs/48935436377/artifacts/16600476758)在模型菜单从 6.1 Sol 选到 6.3 Astra Light，模拟接口收到两次 `gpt-6.3-astra`，界面回复、随机标记和工作目录实际文件内容一致。同轮重新打开时测试机控制台挡住客户端，新建对话未点到，单独补测。
- [两端最终桌面验收](https://github.com/youdaowudao/subdocs/actions/runs/48937310906)在 `2c823289aa50282fe33a80e2460e9b1d34009479` 通过。针对控制台遮挡和 WSL 提示打断输入，重开时按需从任务栏恢复，并在发送前读回测试标记。[Windows 报告及截图](https://github.com/youdaowudao/subdocs/actions/runs/48937310906/artifacts/16600559980)中两次请求模型正确，实际文件 Astra-b7abe39718.txt 内容匹配，结束客户端进程并重新打开，点击 New chat 后仍显示 6.3 Astra Light。Mac 同轮也核对实际文件、重开状态和目录路径。安装包及下载资源与冻结成品一致。

## 验收边界

使用测试凭据和回环模拟接口，未验证真实中转鉴权、计费、上游推理效果或真实长任务。Mac 从浏览器下载后的管理员认证仍待真实用户环境验证。未推送正式主线。正式域名的版本、文件哈希、下载头和部署结果须在正式推送后核对。
