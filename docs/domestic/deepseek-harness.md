---
sidebarTitle: DeepSeek Harness
---

# DeepSeek Harness 接入国产模型

DeepSeek Harness 是 DeepSeek 官方开源的编程 Agent，能读取本机项目、修改文件和执行命令。本文在它的 **设置 → 模型** 里添加 UseGoodAI，让它用中转站的 DeepSeek 模型干活，不用改配置文件。

需要一个 **DeepSeek 分组** 的 UseGoodAI API Key，创建方法看 [快速开始](/quick-start)。

## 1. 安装 DeepSeek Harness

下载官方桌面版并安装：

- Windows：[dsh-latest-windows-x64.exe](https://download.deepseek.com/desktop/dsh-latest-windows-x64.exe)
- Apple 芯片 Mac：[dsh-latest-macos-arm64.dmg](https://download.deepseek.com/desktop/dsh-latest-macos-arm64.dmg)

## 2. 添加模型提供商

打开 **设置 → 模型**，点击 **添加模型提供商**。

![点击添加模型提供商](/images/deepseek-harness/dsh1.png)

## 3. 填写 UseGoodAI

切到 **自定义模型 API**，按下表填写：

| 字段 | 填写 |
| --- | --- |
| Provider ID | `usegoodai` |
| 显示名称 | `USEGOODAI` |
| API 地址 | `https://api.usegoodai.com` |
| API 协议 | `OpenAI Chat Completions` |
| API 密钥 | DeepSeek 分组的 UseGoodAI API Key，以 `sk-` 开头 |

![切到自定义模型 API 填写](/images/deepseek-harness/dsh2.png)

点击 **添加模型**，按下表填写，然后点击 **创建提供商**：

| 字段 | 填写 |
| --- | --- |
| 模型 ID | `deepseek-v4.1-flash` |
| 上下文窗口 | `1M` |
| 最大输出 token 数 | `384K` |

![填写模型 ID、上下文窗口和最大输出](/images/deepseek-harness/dsh3.png)

## 4. 选择模型并测试

关闭设置，点击 **选择工作区** 选中要处理的项目文件夹。新建会话，在模型选择器里选 `deepseek-v4.1-flash`，发送 `测试`，能正常回复就接入完成。

## 用其它国产模型

一个提供商只填一个分组的 Key。要用 Kimi、千问等其它分组，再点一次 **添加模型提供商**：Provider ID 换一个，例如 `usegoodai-kimi`；API 密钥填该分组的 Key；模型 ID 填该分组的模型；其余照第 3 步填写。分组和模型 ID 看 [Qwen Code 的分组表](/domestic/qwen-code#_2-每个分组建一个-key)。

## 常见错误

| 现象 | 处理 |
| --- | --- |
| `401` | 重新复制 UseGoodAI API Key |
| `403` / `model not found` | Key 和模型不在同一分组，换成该模型所在分组的 Key |
| 模型选择器里没有刚加的模型 | 回到 **设置 → 模型**，确认已点击 **创建提供商** |
