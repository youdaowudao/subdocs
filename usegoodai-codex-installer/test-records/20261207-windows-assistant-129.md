# Windows 接入助手 1.2.9 发布前验收

候选日期为 2026-12-07。测试提交为 `f32e06248617afbbeeff39218b9eb85590d9fa4c`。正式站当前提供 1.2.8。

## 改动范围

- Codex、Claude、Antigravity 页签突出网站一键导入，粘贴密钥改为一行备用入口「一键连接」。Codex 将生图、国产模型、中文化和检查更新放入两行四张卡片。两种子页面保留原有大按钮。
- Windows 更新检查区分有新版、已是最新和失败。启动检查前先接收传入的网站导入链接，导入期间禁用重启。手动检查结果与接入结果各自显示，新版及重启按钮在标题行右侧。沿用原下载、校验、重启和启动接管逻辑。
- 客户教程、合集 Windows 说明及按名称定位按钮的测试同步更新。Mac 助手 1.1.20、生图工具 0.10.12、国产模型 1.0.3 继续使用上一版成品。无需额外配置、数据迁移或活动启用。

## 成品

| 文件 | 版本或标识 | SHA-256 |
| --- | --- | --- |
| Windows x64 EXE | 1.2.9，20,819,456 字节 | `ccc7aacb84ce3c36847b57e476c343db91d8af504e4a7bffc3743a288d185c06` |
| 工具合集 ZIP | `中转站快速导入工具_20261207-1750.zip` | `eabb3b947a1b02878acea6c9402e5fb7b3fe084ab78e8309ee5d64529acc3178` |
| 独立 Mac 助手 ZIP | 1.1.20 | `eda59f487f15e26da47bab277c24a9bc3812e5af554f6972173aba880de06ea8` |
| 回退 Windows EXE | 1.2.8 | `499901513037c6d51590b98b129edadc897602271d84b612495fb68283fa8274` |
| 回退工具合集 ZIP | `中转站快速导入工具_20261205-1957.zip` | `8d4efb002da8d0f8cbbacb5ebf934d758c45c22484d95d40588ba20c2cc860ea` |

从正式域名下载核对了 1.2.8 的 EXE 和合集，两个回退文件均逐字节一致。解包核对 1.2.9 的合集，只替换了 Windows EXE 和 Windows 使用说明。Mac 项目内容及权限均一致。

## 验收结果

- 本机 Go 测试四个包通过，按正式路径验证 PE 资源和版本。Node 161 项中 154 项通过，本机无 PowerShell，7 项跳过。Chromium 在 404×651 客户区模拟八种首屏状态，均无横向或纵向滚动。首轮测得生图未安装页溢出，压缩指引后复测通过。
- 执行一次 `codex review`，模型为 `gpt-6.2-sol`，推理等级 `xhigh`。修正了启动导入与重启的竞态、手动检查结果被接入操作覆盖、响应中断提示、导入卡白字对比度、窗口定位及说明文案。启动竞态和手动检查并发均有复现用例。
- 候选提交的 Mac 国产模型导入门禁、国产模型导入回归、发布文件检查全部成功。 [工具发布门禁](https://github.com/youdaowudao/subdocs/actions/runs/47791182620)
- Windows 11 Enterprise ARM（26200，x64 转译）完整回归成功。实际打开 1.2.9 EXE 并核对单实例、冷启动及已有窗口导入、与 1.2.8 的交接。实际点击已装旧版的生图升级，保留已保存的密钥，缺 Key 时不写入额外密钥。国产模型实际确认导入 10 个模型并保留默认模型和 Key，内置脚本与上层发布副本一致。生图链接回归用本机模拟服务完成 7 项，包括连点合并、切回 Codex 和 Claude、凭据隔离及修复安装。 [Windows 助手完整回归](https://github.com/youdaowudao/subdocs/actions/runs/47791182602)
- Windows 更新回归从同源码的旧版本号夹具经本机模拟下载站安装正式候选。查看了检查中、已是最新、检查失败、有新版和重启后截图。标题行位置、损坏程序拒绝、重试、旧启动器再次进入 1.2.9 和凭据哈希保留均通过。导入或手动检查产生长提示时允许滚动以显示完整提示。 [更新窗口及证据](https://github.com/youdaowudao/subdocs/actions/runs/47791182602)
- 同字节成品的逐项启动稳妥性测试成功。Mac 在 Apple 芯片运行器重新签名并模拟浏览器下载打开，两个 ZIP 的哈希与候选一致，未出现「已损坏」。人工点「仍要打开」并输入密码后再打开未验证。 [Windows 启动稳妥性](https://github.com/youdaowudao/subdocs/actions/runs/47784215765) · [Mac 签名和打开](https://github.com/youdaowudao/subdocs/actions/runs/47784215712)
- Windows 10 Enterprise x64 19045 和 Windows 11 Enterprise x64 26300 均通过真实桌面布局及中文化入口用例。Windows PowerShell 分别为 5.1.19041.3803 和 5.1.26100.9444。两端桌面探针收到了真实模拟鼠标、键盘输入，正式 EXE 哈希一致，逐张人工核对三个页签及两个子页面截图，五个首屏完整可见且无滚动条。点击中文化卡已打开独立 PowerShell，缺少官方 App 时显示失败并保留窗口，关闭后助手恢复可用。 [Win10/Win11 首屏和按钮验收](https://github.com/youdaowudao/subdocs/actions/runs/47792804513)

## 补充验证与限制

- 首轮两个 Windows x64 虚拟机已实际打开各首屏。中文化启动了 PowerShell，窗口测试读不到按钮下的运行说明，未测完后续用例。已将运行说明的检查移到前端用例，实际桌面继续核对按钮禁用、PowerShell 和运行结果。后续桌面探针因共享盘安全提示、Windows 首次登录动画而超时。探针改由本机目录启动，等首次登录动画结束，并仅在探针自己的 PowerShell 进程使用 `RemoteSigned`。探针改用 Windows 原生按键发送测试标记，并按实际窗口进程和中文标题处理首次登录的搜索窗。正式 EXE 字节一致。 [首轮桌面验收](https://github.com/youdaowudao/subdocs/actions/runs/47782799408) · [共享盘探针证据](https://github.com/youdaowudao/subdocs/actions/runs/47784596829) · [本机探针诊断](https://github.com/youdaowudao/subdocs/actions/runs/47786278300) · [PowerShell 执行策略](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies?view=powershell-7.5)
- Win10 和 Win11 x64 安装官方 ChatGPT 26.1201.5006.0 后的完整中文化用例，现有脚本等待 ChatGPT 页面超过 120 秒，成功倒计时及写入缓存未通过。这次 UI 改动的脚本入口、运行中提示、禁用和失败路径已单独验证。 [Win10 完整中文化记录](https://github.com/youdaowudao/subdocs/actions/runs/47790105481) · [Win11 完整中文化记录](https://github.com/youdaowudao/subdocs/actions/runs/47791225500)
- Claude 补充验收中，官网下载版通过原生注册和真实用户配置写入，重开后未成为前台窗口。商店版未能在运行账户注册。真实主站 Key 鉴权、计费及模型输出未验证。 [Claude 渠道补验](https://github.com/youdaowudao/subdocs/actions/runs/47784801921)
- Antigravity 较早的运行因前台准备或交互中断，后续补验通过。Windows 助手界面、系统链接和 EXE 命令入口另行通过，使用同一候选源码与本机模拟服务。 [Antigravity 三平台补验](https://github.com/youdaowudao/subdocs/actions/runs/47791182670/attempts/2) · [Windows 原始入口](https://github.com/youdaowudao/subdocs/actions/runs/47787651012)
