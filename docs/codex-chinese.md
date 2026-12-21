---
title: Codex 改中文版
---

# Codex 改中文版

如果 Codex 桌面版已经显示中文，无需运行一键中文化。只有在桌面版无法获取官方语言配置、界面仍为英文时，才需要使用下面的命令。

请先完成接入或登录，进入 Codex 主界面后再执行一次中文化。运行过程中会临时关闭并重新打开 Codex 检查语言缓存，完成后自行重新打开即可。如果在登录前运行，先完成接入，再执行一次中文化。

Windows：按 Win 键，输入 `PowerShell`，按回车打开，粘贴运行：

```powershell
irm https://docs.usegoodai.com/install/chinese.ps1 | iex
```

Mac：按 Command + 空格，输入「终端」，按回车打开，粘贴运行：

```bash
curl -fsSL https://docs.usegoodai.com/install/chinese.sh | bash
```
