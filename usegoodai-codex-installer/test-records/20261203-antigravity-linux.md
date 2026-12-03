# Linux Antigravity Shell 1.0.7 / Mac 1.1.20 兼容同步验收（2026-12-03）

状态：本地冻结候选，未正式站发布。

## 实际变更

Linux 原有终端命令接入，从旧的专用启动环境和 CLI shell hook 改为与 Mac 共用原生用户文件 `~/.gemini/config/config.json`。App 和 agy 接一次，从原入口打开。保留用户旧解压路径、命令 `connect/cli/open/status/restore/cli-restore`；旧受管接入成功迁移，外来配置不覆盖，文件权限 600，原有无关设置保留，写入失败回退。只读识别会话中的外来网关，Key 不进命令参数，不写全局环境，无新增常驻程序。Linux 使用已有 Python3、GNU 文件工具和官方 App 包内公开版本元数据；不执行 App 查询版本。实际 CLI 1.5.22 正常退出后可能保留软件后台升级进程，仅针对确切已安装 CLI 的该非对话模式识别，其他活跃客户端继续拒绝修改。

Mac 1.1.20 只同步同一份 Shell 资源、成品版本和相应校验；原入口、接入及恢复行为保持。Windows 1.2.6、生图和国产模型成品内容原样保留。

- 源码 `ef057db113c725ff40ec2aac32f935b1e3308bcc`；冻结交付提交 `2216db3dcd17ebe3623c447273352d2dc273cab1`。
- Mac 单独 ZIP SHA-256 `eda59f487f15e26da47bab277c24a9bc3812e5af554f6972173aba880de06ea8`。
- 三工具合集 SHA-256 `7170d902cd93aa9f7ba8e486d251db2738130de1aca21cf24d6f2a1fe6d08d30`。
- Windows EXE 单独及合集 SHA-256 `dc16785b7e8cef6ed6e422bc59528fb14939424744bc2c3143e73455a44879a3`，不变。

## Linux 真实验收

两个独立环境：本地 Debian 13.7 x64 和 GitHub Ubuntu 24.04 x64；Xvfb/Openbox 真实虚拟 X11 交互窗口，正常 GIO 桌面条目。Google 官方 App 2.37.0 / CLI 1.5.22，官网下载包哈希核对。实际源码 Shell 夹具只把固定服务 URL 改为同机模拟网关。没有使用真实 Key，没有专用网关环境变量或管理员配置。辅助标题请求与带工具声明的真实对话分开，实际前台截图、不同提示 nonce、CLI 输出和网关认证记录核对一致。

| 项目 | 结果 |
| --- | --- |
| 原命令接入、识别解压路径、旧 App/CLI 受管档迁移 | 通过 |
| 假 Key、外来 URL、重复键 JSON、链接、不安全权限、旧版本、互斥 | 通过 |
| Linux App 正常 GIO 启动、退出后重开 | 两次实际前台对话回复，正确 nativeTurn |
| 新 Bash CLI、换 Key、CLI 再对话 | 两次真实回复，正确新旧 synthetic key |
| 旧 open 命令兼容 | 不注入变量、命令及时结束，实际第三次 App 对话用新 Key |
| 恢复与正常打开 | 600 文件中的受管字段清除、无关标识保留；实际官方登录页，模拟网关未新增请求 |
| 本地 Shell 输入/配置回归 | 14 项通过，含 Fish 旧 PATH、Bash 输入遮蔽、状态和恢复 |
| Go connect/macapp、站点脚本/旧界面检查 | 通过，15 项站点定向及最终发布文件 35 项通过 |

## Mac 与 Windows 回归 / 冻结成品

- [实际 Linux、Mac 与 Windows 源码回归](https://github.com/youdaowudao/subdocs/actions/runs/47107129226)：Linux 常规及最新实际 product、Mac 正常 App/CLI/换 Key/恢复/网站 v2、Windows 真实入口各 job 成功。该源码阶段独立精确 ZIP 检查因仓内仍是旧 Mac 成品而失败，不作为最终冻结成品结果。
- [Mac 构建打包](https://github.com/youdaowudao/subdocs/actions/runs/47107129250)。
- [精确冻结 Mac 1.1.20 签名成品命令及网页入口](https://github.com/youdaowudao/subdocs/actions/runs/47108589413)：真实固定端点拒绝假 Key HTTP 401，实际界面提示准确，文件不创建、精确 ZIP 哈希一致。
- [冻结提交的三项既有发布门禁](https://github.com/youdaowudao/subdocs/actions/runs/47108569877)。
- [Mac 整体签名、隔离标记首次打开](https://github.com/youdaowudao/subdocs/actions/runs/47108569939)：所有 App codesign 验证成功、两份 ZIP 重新签名逐字节一致。手查首次实际提示为正常未公证授权，不是“已损坏”；此运行未完成管理员授权及后续启动，不把 workflow 绿色冒充实际授权后启动。前次已到正常管理员密码窗口，本次仅同步资源不重复额外授权实验。
- [同一源码的 Windows 完整助手回归](https://github.com/youdaowudao/subdocs/actions/runs/47107129298)通过。冻结打包后自动重复运行 [47108569912](https://github.com/youdaowudao/subdocs/actions/runs/47108569912) 的更新完成窗口被 WindowsTerminal 抢前台，按既有真实 UI 检查记为未验证；Windows EXE 哈希未变，未重做 Windows 产品。

未覆盖：真实中转成功鉴权、计费、实际发行新版未来兼容、Linux 实体 GNOME/KDE 菜单固定入口、注销重启及第二 GUI 账户；Mac Intel、第二 GUI 账户、其他 OS 版本、系统重启及下载后真实管理员授权的后续启动仍沿用[前次记录](20261203-antigravity-mac.md)的未验证口径。原有三个发布门禁保持，无新增发布阻断条件。
