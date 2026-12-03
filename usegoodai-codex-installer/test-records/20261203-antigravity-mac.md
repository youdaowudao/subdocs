# Mac Antigravity 1.1.19 / Shell 1.0.6 验收（2026-12-03）

状态：本地冻结候选，尚未正式站发布。

## 变更及冻结内容

原 Mac 助手的 Antigravity 菜单、网站 v2 链接和命令入口保留。Mac 端统一调用随签名 App 封装的 Shell/JXA，直接写当前用户 `~/.gemini/config/config.json` 的原生网关和模型字段。App、CLI 共用，退出重开时无需专用启动方式。拒绝外来网关、管理员配置和冲突环境，受管旧配置迁移、正常恢复、600 文件权限及写入读回均维持。Key 不作命令参数，不写全局会话环境，不改官方 App。

1.1.18 是未发布的开发候选；真实系统 Bash 3.2 曾将中文标点前未加花括号的变量解析错，造成 HTTP 状态码与冲突字段名称截断。1.1.19 修正并在实际 Bash 3.2 检查完整 UTF-8、状态码和字段名。

- 源码候选：`cdcdd87`；冻结交付及门禁提交：`7440e19a596ba23170980891c9fbfd2cf57c720c`。
- Mac 单独 ZIP SHA-256：`e94ec4198820d9faadcf29f229e60a4ba3728efc2c706116a68124f1ecfaa74f`。
- 三工具合集 SHA-256：`daf69a82294c2e48d86a14eb288a1aaadc2a641c87bd7b1de2350c16c731db65`。
- Windows 1.2.6 冻结 EXE（独立与合集相同）SHA-256：`dc16785b7e8cef6ed6e422bc59528fb14939424744bc2c3143e73455a44879a3`；Mac 生图和国产模型 App 内容原样保留。

## 真实验收

Apple 芯片 macOS 15 hosted runner，同当前 Aqua 图形账户；Google 官方未修改签名的 App 2.37.0，官网 CLI 1.5.22。产品成功接入实验只把交付脚本固定的服务 URL 在独立测试副本替换为同机模拟网关，并对测试副本临时签名；没有真实凭据、没有网关环境变量或管理员文件。每个对话的唯一合成提示在实际请求、屏幕回复及 CLI 输出中匹配，已经逐张查看截图。

| 项目 | 结论 |
| --- | --- |
| App / Shell 接入、旧助手档与 CLI 凭据迁移 | 通过，原生文件写读一致，助手元数据不保留 Key |
| 新无效合成 Key 及外来 URL 拒绝 | 通过，明确 HTTP 401 / 外来字段，原配置不改 |
| 普通 LaunchServices 与 Finder 关闭重开 | 通过，两次前台新对话回复及网关请求一致 |
| 原生 Terminal 新窗口 CLI | 通过，实际 CLI 回复与网关记录一致 |
| Shell 换 Key、助手状态、CLI/App 新 Key | 通过，不需重新注入环境 |
| 网站 v2 系统链接 | 通过，同源码独立 mock 夹具实际注册、正常链接打开、成功窗口、配置写入与恢复 |
| 恢复，重新打开原 App | 通过，原生受管字段移除、保留无关标识、官方登录页截图、mock 无新请求 |
| 文件权限及独立 UID 读取 | 通过，600，已验证另一普通 UID 无法读取；不等于第二 GUI 会话验收 |
| 冻结签名 ZIP 命令及网页入口假 Key 拒绝 | 通过，真实固定端点 HTTP 401，拆包验证与发布脚本逐字节一致；图形提示正确且三个配置文件均未创建 |
| Go connect/macapp、Linux 既有 Shell 六项、本地发布文件 35 项 | 通过 |
| 既有三项发布门禁 | 通过，同一冻结交付提交 |
| 冻结 ZIP 整体签名、首次带隔离标记打开 | 签名有效、重新签名逐字节一致；实际首次提示为普通未公证安全提示，不是“已损坏” |
| 额外正常授权补证 | 可见 Done、系统设置 Open Anyway、第二次 Open Anyway 都实际完成，下一步要求管理员密码。密码未输入、授权后启动未验证；不新增发布门禁 |

Actions：
- [1.1.19 Mac 真实产品、Linux 与 Windows 原入口回归](https://github.com/youdaowudao/subdocs/actions/runs/47094584740)：Mac、Linux、Linux 新文件研究及 Windows 各 job 成功；该源码阶段的独立冻结成品检查因仓内尚为旧 ZIP 未通过，不作为最终成品结果。
- [精确冻结 1.1.19 签名 ZIP：命令和网站真实拒绝假 Key](https://github.com/youdaowudao/subdocs/actions/runs/47095015287)：只派发精确成品入口检查，其他用例沿用同一源码的实测记录。
- [Mac 助手构建](https://github.com/youdaowudao/subdocs/actions/runs/47094584609)。
- [最终冻结提交三项工具发布门禁](https://github.com/youdaowudao/subdocs/actions/runs/47095004550)。
- [Windows 快速接入助手回归](https://github.com/youdaowudao/subdocs/actions/runs/47095004448)，冻结 EXE 不变。
- [最终合集及独立 Mac ZIP 整体签名和隔离标记首次打开](https://github.com/youdaowudao/subdocs/actions/runs/47095004363)：签名与重新签名哈希一致，初次正常系统提示不是“已损坏”；原脚本并未完成正常授权，不以其绿色状态冒充授权后的启动。
- [独立正常首次授权补证](https://github.com/youdaowudao/subdocs/actions/runs/47100324333)：普通 GUI 完成两次可见确认，系统要求管理员密码时按正常安全边界停止。该补证是独立诊断，不合并新增检查到发布 workflow；原有签名与发布门禁均未改变。

## Linux 研究及范围

同一用户文件被最新版 Linux x64 App 2.37.0 和 CLI 1.5.22 读取。Ubuntu 24.04 的 Xvfb/openbox 虚拟 X11 用标准 GIO 桌面条目启动两次实际回复，CLI 实际回复，移除网关后正常打开显示官方登录页，模拟网关无新请求。配置文件 600。研究成功；本次未把 Linux 产品切换到新机制，原有 Linux Shell 接入行为与 Windows 冻结方案不变。

尚未验证：下载后的真实管理员密码授权及随后的启动（已实际到达正常授权窗口）、真实中转成功鉴权及计费、Mac 真实系统注销/重启、第二 GUI 用户、Intel 和其他 macOS 版本、后续 Antigravity 未发布版本、Linux 实体 GNOME/KDE 会话及重启。原生文件新位置尚非 Google 正式文档化的 gateway 入口，后续版本需要继续回归。助手菜单打开 Terminal 的首次控制授权依然由用户按系统正常流程处理。
