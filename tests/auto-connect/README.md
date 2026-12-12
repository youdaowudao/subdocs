# 助手与网站怎样交接本次接入

本目录提供网站侧的可执行样例和两端测试。助手的正式实现位于 [handoff.go](../../usegoodai-codex-installer/quick-connect/connect/handoff.go) 和 [batch.go](../../usegoodai-codex-installer/quick-connect/connect/batch.go)。[website.mjs](website.mjs) 由本地测试和预览测试调用。真实主站仍需要接入自己的登录、注册和密钥接口。本目录没有用户账号、真实凭据或可部署的主站页面。

## 助手如何选择入口

已有密钥的项目直接接入。剩下的用途合并查询一次 `GET /auto-connect.json`。没有待取密钥的用途时不查标记，也不开浏览器。

| 主站响应 | 助手行为 |
|---|---|
| HTTP 200、`application/json`、响应不超过 1024 字节且版本为 `{"version":1}` | 开本机起始页，由脚本跳转主站 `/auto-connect` |
| 返回首页 HTML、404、不识别的版本或不支持此功能 | 打开已有 `/keys`，接受各软件原有的一键导入链接和手动粘贴 |
| 请求超时、无法连接或服务端 5xx | 缺项保留原配置和选择，可直接贴入完整密钥，已完成的项目不回退 |

不根据 HTTP 200 推断页面存在。正式接入前先独立验证主站页面，完成后再提供版本标记。旧协议 `usegoodai://import` 只处理单项，沿用 `v/app/key/name`。无论哪条路径，用户明确指定的密钥优先。小窗仍在等其他项时，同一把密钥重复送达不应再次关闭程序、重写配置或丢失其他选择。

## 主站前端要接哪些数据

1. 读取 `readRequest(location.hash, document.referrer)`。缺参数、过期或非法字段立即停止。读完清除地址栏片段。来自同一端口 `http://127.0.0.1:<port>/` 才满足样例的自动继续条件。浏览器未提供该来源时只在用户主动点击「交给助手」后继续。普通打开站内页不能新建密钥。
2. 未登录时用 `beforeLogin(sessionStorage, fragment, referrer)` 保存该标签页的公开请求。登录、注册、邮箱验证和第三方登录只传站内返回路径 `/auto-connect`。返回后用 `afterLogin(sessionStorage)` 一次性取出并复核期限。注册页需把返回路径带给邮箱验证页。不要把用户信息、密钥和登录凭据写入这个临时记录。
3. 已登录后调用 `collect(request, api, clicked)`。由主站给出下表的适配方法。跨标签页使用现有分组锁，在锁内查询和创建。`null` 表示当前不能继续。只处理本次请求的用途，不需要设备注册、长期授权或助手内的换号流程。
4. 将逐项结果传给 `returnURL(req, items)`，用页面导航交回。收到助手确认前不能报导入成功。网页只能说明结果已交给助手，本地写入以助手逐行读回为准。页面过期或助手已关，回到助手重新接入。

| 样例需要的方法或值 | 主站现有来源与约定 |
|---|---|
| `loggedIn`、`balance` | 当前登录态和可选的已知余额。无需专门查询余额 |
| `availableGroups()`、`importAppForGroup(group)` | 复用 `GET /api/v1/groups/available` 的可用组和现有用途映射。按返回顺序取首个匹配组。上线前核对画图映射与推荐顺序 |
| `listAll(groupID)` | 复用 `keysAPI.list` 分组筛选并翻页。在组内按创建时间、ID 降序选择一把完整密钥 |
| `withGroupLock(groupID, fn)` | 使用现有分组锁，避免多个标签页各自创建 |
| `createWithIdempotency({group_id,name}, id)` | 使用已有创建能力，名称为分组名，返回 `{key,replayed}`。编号由本次随机 ID、用途和分组组成。遇到重放或响应丢失先复查原组，再用相同编号至多重试一次 |
| `isNetworkError(error)` | 区分网络问题和明确拒绝。查询失败不触发新建 |

只复用该组未删除、未过期且状态为 `active` 或 `quota_exhausted` 的密钥。不可用的密钥不参与自动选取。用户已有 IP 限制、余额不足或额度用完时返回原密钥和已知提示，不换组、不另建。没有符合条件的密钥才尝试创建。其他用途仍可以先完成。

## 传输字段

| 方向 | 格式 |
|---|---|
| 启动 | 助手监听 `127.0.0.1:0` 分配的端口，打开 `/start/<id>`。网页跳至主站 `/auto-connect#<请求>`。请求是 UTF-8 JSON 的无填充 Base64URL 编码 |
| 请求 | `v=1`，`port` 为端口数字，`id` 为 32 个随机字节的无填充 Base64URL，`public` 为临时 P-256 非压缩公钥的同种编码，`expires` 为毫秒时间戳，`apps` 为仍缺密钥的不同用途。有效期 30 分钟 |
| 回包 | `{v,port,id,items}`。每项含 `app`，再选 `key` 或 `error` 其中之一。`name`、`notice` 可选。未知或遗漏的用途逐项显示未完成，重复项或超出原请求的回包整体拒收 |
| 加密 | 双方各用一次性 P-256 密钥。对 ECDH 的 32 字节共享值拼接 UTF-8 的 `id` 求 SHA-256，作为 AES-GCM 密钥。附加认证数据为 `usegoodai:1:<port>:<id>`。按顺序拼接网页 65 字节公钥、12 字节随机 IV、密文和认证标签，再做无填充 Base64URL，编码后最多 32768 字节 |
| 交付 | 导航到 `http://127.0.0.1:<port>/return#<密文>`。本机页移除片段，再由同源 `POST /accept` 提交。仅接受首份合格结果。取消、过期或重发后旧页不能写入。未改变主站 `form-action 'self'` 策略 |

用途是 `codex`、`image`、`claude`、`antigravity`，Mac 不请求 `claude`。国产模型在本地导入。失败代码包括 `NO_GROUP`、`NO_KEY`、`CREATE_FAILED`、`OFFLINE`、`UNSUPPORTED`。已知限制由 `refusalNotice` 映射成短提示，不展示网关返回的任意文本。

该机制保护本次传输并校验批次，不能证明结果由主站签发，也不能抵御可读本机配置的恶意程序。正式主站接入前要核对发起条件和登录返回行为。这里的样例只用合成数据。保留原有单项入口，无需为本流程新增数据库字段、后台任务或独立计费接口。

## 怎样验收

```bash
node --test tests/auto-connect/website.test.mjs
(cd usegoodai-codex-installer/quick-connect && go test -count=1 ./connect ./macapp .)
```

- `picker-ui.cjs` 与 `local-browser.cjs` 分别测试真实 Chromium 中的小窗操作和回传。`PLAYWRIGHT_PATH` 可指向已安装的 Playwright 模块。后一个测试还要指定 Go 测试程序和证据目录，见脚本开头。
- `auto-connect-desktop.yml` 在隔离运行器中使用已打包的 EXE 和签名 App。HTTPS 域名只映射到测试机。新页模拟批量交回。旧页通过可见按钮分别导入 Codex 两次和生图一次。检查浏览器真实点击、前台、未完成提示、重复提交前后配置时间、最终密钥与程序文件。
- `domestic-models-desktop.yml` 从合集打开助手，再到官方桌面窗口选模型、新建任务、核对模拟请求、指定文件和重开后的选择。`mac-window.swift` 同时核对前台程序、遮挡、屏幕像素和文字。故意放遮挡层的反例必须被拦住。
- `antigravity-candidate.yml` 使用旧版 1.0.4 真实脚本生成本机输入，用当前签名包检查离线迁移和恢复，另有官方 App 与 CLI 的请求测试。`mac-sign.yml` 检查带下载隔离标记的两份 ZIP。卡在密码框的测试只能记录已到达该步骤。
- 真实主站仍需检查登录与注册返回、首组选择、创建及重放、额度用完时的单项按钮、已加载密钥离线交付和首页 `step3ImageMac` 的旧 App 名。测试页不放进 `docs/public` 或生产函数。模拟回传不能证明真实登录、计费、上游服务和首次系统放行已经通过。
