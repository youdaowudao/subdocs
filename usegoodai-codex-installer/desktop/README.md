# 构建接入助手

本分支的合集有一个 Windows x64 助手和一个 Apple 芯片 Mac 助手。两个平台各自带一份 `使用说明.txt`。窗口、接入逻辑和生图嵌入程序在 [quick-connect](../quick-connect/README.md) 维护。这里负责平台打包、清单和签名。

## 生成候选成品

1. 在已分配的测试分支运行 `mac-quick-connect.yml`。核对运行的提交和准备打包的源码。Mac 作业执行 `python3 desktop/build.py --mac-only`，再运行 `sign_mac.py` 给整个 App 做临时签名。下载 `usegoodai-quick-connect-mac-arm64` 附件里的 ZIP 和 `mac-signed-picker-evidence` 的窗口证据。
2. Windows 通过 `quick-connect/build.py` 构建 x64 EXE。`antigravity-candidate.yml` 的两个 Windows 作业都会构建这个助手，可对照哈希。窗口测试在中文 Windows 10 和 Windows 11 x64 交互桌面分别运行。通过前需核对实际前台、点击、输入、结果和文件。
3. 需要在一个目录核对两平台结构时，在本目录运行下面两条命令。输入必须是对应源码构建的 Mac 启动器，输出目录 `../dist/desktop/` 会被重建。重新组装的 App 还需要在 Apple 芯片 Mac 上对完整内容签名和验证。

```bash
unzip -q <Mac下载包> -d <空的解压目录>
python3 build.py --mac-launcher "<空的解压目录>/UseGoodAI中转快速接入助手.app/Contents/MacOS/launcher"
```

Mac 保留 `com.usegoodai.codex-config` 和 `usegoodai://` 协议。`launcher` 显示原生窗口。`Resources` 内只有 `antigravity.sh` 和 `codex-models.sh` 两个业务脚本。打包前逐字节核对 `../install/` 与文档站安装副本，生图工具已嵌入助手。原有通用启动器和打包函数仍可供生图子项目的独立构建脚本使用。

## 核对交付内容

- 将候选 EXE 与完整签名的 Mac App 组装到 `docs/public/download/usegoodai-tools.zip`。两个子目录分别放 `1.UseGoodAI中转快速接入助手.exe` 或同名 `.app`，各放一份简短说明。根目录不放说明、校验或构建记录。
- 独立下载使用 `usegoodai-quick-connect-windows-x64.exe`、对应的更新清单 `.json` 和 `usegoodai-quick-connect-mac-arm64.zip`。保留 `previous/` 上一套成品。`docs/public/_headers` 里的合集附件名使用 `中转站快速导入工具_年月日-时分.zip`。
- 在仓库根目录执行 `node --test tests/quick-connect-download.test.mjs`。核对合集与单独下载的文件、脚本、版本、Windows 清单和附件名。在真实 Mac 运行 `mac-sign.yml` 检查两份 ZIP。临时签名没有 Apple 公证，首次下载仍可能触发安全拦截。到达密码框只能证明这一步，放行后的启动需要另行验证。
- 发布前的三项检查与应用操作验收分开记录。[验收说明](../../tests/auto-connect/README.md)列出各作业证明的范围。此分支只准备测试成品和预览教程。禁止据此更新正式站或主线。

## 早期打包记录

2026-10-24 在 Linux 完成启动器 2 项 Go 测试和 3 项 Python 包装测试，全部通过；六份成品的 Windows x64、Mac arm64 架构及内置脚本/程序均已核对。

2026-11-01 在 Linux 完成启动器 Go 测试和 6 项 Python 包装测试，全部通过；快速接入助手 exe（x64 窗口程序）、两份 Mac `.app` 与网站下载文件均已核对。
