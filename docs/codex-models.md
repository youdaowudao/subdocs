---
title: 给 Codex 导入国产模型
sidebarTitle: 导入国产模型
---

# 给 Codex 导入国产模型

国产模型导入工具让已接入 UseGoodAI 的用户在 Codex 里切换 GPT 和 10 个国产模型。工具会更新本机 `.codex/config.toml` 和模型列表，加入 `gpt-6.3-astra`，保留原来的默认模型、接口和 Key。

## 1. 一键导入

导入成功后会自动关闭 ChatGPT 和 Codex，运行前先结束正在进行的任务。

下载并解压[中转站快速导入工具](/download/usegoodai-tools.zip)。

- **Windows** 打开 `Windows-x64` 里的助手。关闭「一键自动接入中转站」小窗，点 **国产模型 → 导入国产模型 → 确认导入**。已导入过时点 **重新导入国产模型**。
- **Apple 芯片 Mac** 打开 `Mac-Apple芯片` 里的接入助手，只勾选 **国产模型**，点 **接入**。单独导入模型无需密钥。[首次打开遇到拦截](/quick-start#mac)时按系统提示放行。

<details>
<summary>Linux 或使用终端导入</summary>

Windows 打开 PowerShell，Mac 和 Linux 打开终端，运行对应命令。Linux 需要 Node.js 16 或更高版本。

::: code-group

```powershell [Windows]
irm https://docs.usegoodai.com/install/codex-models.ps1 | iex
```

```sh [Mac / Linux]
curl -fsSL https://docs.usegoodai.com/install/codex-models.sh | sh
```

:::

</details>

## 2. 切换分组并选择模型

在管理后台 **API 密钥** 页面，点击 Codex 所用 Key 旁的 **选择分组**，按下表切到要用的分组。价格看 [模型价格](/models)。

| 分组 | 模型 ID |
| --- | --- |
| DeepSeek 分组 | `deepseek-flash`（DeepSeek V4.1 Flash） |
| 国产之光 | `glm-5.3`、`glm-5.3-flash` |
| Qwen 千问分组 | `qwen3.8-max`、`qwen3.8-flash` |
| Kimi 分组 | `kimi-k3` |
| MiniMax 分组 | `minimax-m3` |
| 腾讯混元分组 | `hy4-preview` |
| 小米 MiMo 分组 | `mimo-v2.6-flash` |

表中是当前导入工具内已经提供、且主站已开放的模型。主站新开放的模型可在 [Qwen Code](/domestic/qwen-code) 按完整 ID 手工添加。

使用 GPT-6.3 Astra 时，把 Key 切回支持该模型的编程分组，在 Codex 桌面版的模型菜单里选 **6.3 Astra**（`gpt-6.3-astra`）。想同时用多个国产分组、不来回切，用 [Qwen Code](/domestic/qwen-code)。

重新打开 Codex，新建任务，在模型选择器里选同一分组的模型，发送 `测试`。能正常回复就导入完成。

## 更新或卸载

升级 Codex 后仍看不到 GPT-6.3 Astra 时，用第 1 步的最新版工具重新导入。原来的本地列表会保留到重新导入时。

卸载只移除本工具导入的国产模型，GPT 和其它配置保留。卸载后会自动关闭 ChatGPT 和 Codex，重新打开、新建任务即可。

::: code-group

```powershell [Windows]
& ([scriptblock]::Create((irm https://docs.usegoodai.com/install/codex-models.ps1))) -Uninstall
```

```sh [Mac / Linux]
curl -fsSL https://docs.usegoodai.com/install/codex-models.sh | sh -s -- --uninstall
```

:::
