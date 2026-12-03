# 2026-12-03 统一工具合集验收

## 成品与范围

| 成品 | 版本 | SHA-256 |
| --- | --- | --- |
| Windows 快速接入助手（x64） | 1.2.7 | `919fa88978c903604cddc8a3154116a0a096a140260e4c6ea5e1efc672573351` |
| Mac 快速接入助手（Apple 芯片，独立 ZIP） | 1.1.20 | `eda59f487f15e26da47bab277c24a9bc3812e5af554f6972173aba880de06ea8` |
| 统一合集 ZIP | Windows 1.2.7 / Mac 1.1.20、0.10.11、1.0.3 | `18ba3216b23c29cdcc6ba6cc4f8c2dc71b6ea8f27c50505e202e4643be927adb` |

生图原生 V0.10.11 对应源码提交 `a25bb8f481d6fd8a6d463f09340f61d101c11ccc`，候选记录 `5334686`。四平台实际成品与站点 SHA256SUMS、安装入口、latest.json 一致：

| 平台 | SHA-256 |
| --- | --- |
| Windows amd64 | `a2c7132b838f19fb9aac6152fd91de6ba704ce5d0c9b7d66291cac9412098fcb` |
| Mac arm64 | `c94a6644f4da2b5d0f51b4270de4114132a6b1415986a0a0d29f7a1a47192c9f` |
| Mac Intel | `e1506eca8f8c00b7e96846a38d4b966159b5effef0ee2ad31285e8245ec3e2a9` |
| Linux amd64 | `6129962e0387b5bf9d00d51bb902d14b105433d0cf0b50281002970d7d825665` |

Windows 只更新原图形助手内置的生图工具及版本标识，不增加新的图形入口，不重新实现 Antigravity、Claude、国产模型、Key 管理或自更新业务。Mac 原助手 V1.1.20（Antigravity 共享 Shell V1.0.7）及国产模型 V1.0.3 保持，第二个 App 换成签名生图 V0.10.11。回退文件取实际上一正式上线的 20261127-1544 合集及 Windows 助手 V1.2.5、原生 V0.9.7；合集 SHA `0da02da28d510aa176bc4dd121a52bfe0dad6da635cbbaeb8acef35bda2ef117`，Windows SHA `cd307f35167269e71f8cf553745a837220c37796def037097aec0bdb6bd94407`。

## 实际验证

- 本地：发布文件、安装脚本、版本/哈希、图形状态及合集相关 21 项测试通过；Linux 原生旧版到新版本升级、四种 Key 状态、原配置与残余 Skill 恢复通过。Go connect/macapp 全量和 vet 通过；指定 gpt-6.2-sol/xhigh 正式初始 Review 和逐次增量 Review 通过。冻结的媒体功能本身及两个实际官方桌面模拟网关验证复用 [原生候选 47104410351](https://github.com/youdaowudao/subdocs/actions/runs/47104410351)。
- [四平台原生升级 47120171221](https://github.com/youdaowudao/subdocs/actions/runs/47120171221)：macOS Apple 芯片、Intel、Ubuntu x64、Windows 11 ARM 上 x64 程序全部通过。Windows ARM 的非原生 x64 下载入口与原生安装器覆盖边界按报告记载。
- [Windows 原生图形和完整回归 47123393428](https://github.com/youdaowudao/subdocs/actions/runs/47123393428)：冻结 `9bab3d27f5c06c418cc235a82614b33ebe503252`；客户端 Windows 11 ARM、交付 x64 程序转译执行。真实前台启动、旧版 V0.9.7 有/缺 Key 更新到 V0.10.11、安装文件哈希和新旧 Skill 迁移/Key 保留、国产模型真实窗口导入、助手自动检查/确认/更新并重启 V1.2.7、网页导入冷启动/连点去重/与 Codex、Claude 凭据隔离及残余恢复均成功。窗口截图和报告在 Actions 产物中。主线候选 EXE 哈希匹配；物理 x64 Windows 机器未新增验证。
- [Windows 启动稳妥性 47120170930](https://github.com/youdaowudao/subdocs/actions/runs/47120170930) 和 [Mac 助手构建 47120594833](https://github.com/youdaowudao/subdocs/actions/runs/47120594833) 通过。
- [Mac 整体签名与实际首次打开 47120171544](https://github.com/youdaowudao/subdocs/actions/runs/47120171544)：macOS 15.8.2 Apple 芯片，三 App 及独立助手整体临时签名，codesign --verify --deep --strict 均成功。重新签名的两个 ZIP 与最终交付候选逐字节一致。四个 App 模拟浏览器下载的隔离标记、实际打开截图均显示正常的 Apple 无法验证开发者提示，不显示“已损坏”；Mac2 隔离后的内部原生程序返回 0.10.11。运行器未成功找到人工「仍要打开」按钮，人工输入密码放行后再次双击未验证；用户按原使用说明放行。
- [Antigravity 三平台 47122022409](https://github.com/youdaowudao/subdocs/actions/runs/47122022409)：冻结 `92683d50b249c56aee1d4bd7878461d0d9a9b75d`，Windows 11 ARM 普通 Explorer App/CLI 路径、Mac 原生入口及冻结成品、Linux 原生 App/CLI 与共享 Shell 全部 5 项成功。后续冻结仅修改测试文件，所有产品文件相同；自动重复触发的 Antigravity 47123393303 已取消，不计为通过或新测试。
- [VPN / 系统代理验证 47120171367](https://github.com/youdaowudao/subdocs/actions/runs/47120171367)：六项均通过，使用发布候选 V0.10.11 和上一稳定版作对照。
- [三项正式发布门禁 47123393791](https://github.com/youdaowudao/subdocs/actions/runs/47123393791) 对 `9bab3d27f5c06c418cc235a82614b33ebe503252` 三项全成功：Mac 国产模型导入门禁、国产模型导入回归、发布文件检查；后续进度专项调整是门禁文件范围外测试，不改变任何工具文件。

## 失败记录与纠正

1. 初步整合 Go 回归仍检查旧 Skill 名称，指定模型 Review 发现，保留其他全部测试断言并迁移路径/引用，真实红例和修正后通过有记录。
2. 47120594853：窗口测试过早将新 manifest 当作安装结束，缺 Key 情况旧空目录尚未清理；等待真实窗口完成后检查相同的文件、Key 和旧路径断言，47122022549 的全部实际窗口步骤通过。
3. 47122022549：旧崩溃日志用例在 panic 展开时提前解除子主 goroutine 等待，有时正常退出；只修测试同步边界，20 次本地循环及最终 Windows 完整回归成功。不改变任何成品。
4. 先前 Antigravity Windows 普通系统入口试跑出现官方 App 前台交互环境不可用；同产品字节的 47122022409 实际前台复测通过，原失败记录保留。
5. 47120171252 的旧同步进度夹具仍给默认异步入口返回同步结果、断言旧版超时语义。只适配专项显式同步命令与当前 1 分钟进度、10 分钟首响应、响应阶段不按旧 60 秒空闲提前终止及生成状态未确认的结论；保留同一场景不重复提交和真实保存进度。产品和三门禁文件不变。最终 [同步进度专项 47124579850](https://github.com/youdaowudao/subdocs/actions/runs/47124579850) 在官方 Codex Windows PowerShell 5.1、PowerShell 7 及 Mac Apple 芯片三个环境均成功，四种场景及直接运行验证全通过。

## 文档与验收界线

文档 0.1.55 最终修正媒体工具安装教程、Banana 2/2.1、Grok 文生/修图规格、Omni 一源编辑、Muse 旁白以及经用户确认的当前价格/可用性展示；85 项定向功能/SSR测试、VitePress 构建与实际本地浏览器价格页检查成功。最终 17 文件经独立复核放行。用户指定 Anthropic 主力和 Gemini 文档价格倍率沿用 0.55/1.1；未操作主站配置。

所有本次 CI 使用合成 Key、本地模拟网关/接口。主站已实测只读目录三个 Omni 模型开放；历史采购及实际计费证据复用，无新增收费调用。生产真实新鉴权、音色/每个尺寸和成片、实际计费均不作为本轮新实单通过项。
