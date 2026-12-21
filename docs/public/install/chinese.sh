#!/bin/sh
# UseGoodAI Codex 中文化 Mac 1.1.5
# MIT License
#
# Copyright (c) 2026 zhenglei410
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

if [ "$(/usr/bin/uname -s)" != Darwin ]; then
    printf '%s\n' '这条命令用于 macOS 上的 ChatGPT 桌面应用。' >&2
    exit 1
fi

python_path="$(command -v python3 || true)"
if [ -z "$python_path" ] ||
   { [ "$python_path" = /usr/bin/python3 ] && ! /usr/bin/xcode-select -p >/dev/null 2>&1; } ||
   ! "$python_path" -c 'import sys; sys.exit(sys.version_info < (3, 9))' >/dev/null 2>&1; then
    printf '%s\n' '需要可用的 Python 3.9 或更新版本。本次没有修改 ChatGPT。' >&2
    exit 1
fi

# UseGoodAI：单文件封装保留上游的应用路径、端口和等待时间参数。
exec "$python_path" - "$@" <<'USEGOODAI_CODEX_CHINESE_PYTHON'
#!/usr/bin/env python3
"""Seed the Codex Statsig i18n cache via a temporary local CDP connection."""
import argparse, base64, hashlib, json, os, socket, struct, subprocess, sys, time, urllib.request
from urllib.parse import urlsplit
from contextlib import contextmanager
from pathlib import Path
import re, signal, threading

# UseGoodAI：构建时嵌入 Windows 共用写入及当前缓存检查脚本，运行时不下载核心。
EXPRESSION = '(async () => {\n    // 只收集诊断元数据，禁止把异常正文、用户标识和配置传给日志。\n    let step = "等待配置服务", source = "未知", length = "未知", enabled = "未知";\n    try {\n    const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));\n    const inspectOnly = __INSPECT_ONLY__;\n    const noBootstrap = __NO_BOOTSTRAP__;\n    const patchAllExisting = __PATCH_ALL_EXISTING__;\n    const targetLayer = "72216192";\n    const targetLayerHash = "4269166702";\n    const cachePrefix = "statsig.cached.evaluations.";\n    const deadline = Date.now() + __READY_TIMEOUT_MS__;\n\n    const getRoot = () => window.__STATSIG__ || globalThis.__STATSIG__;\n    const getClient = () => {\n        const root = getRoot();\n        if (!root) return null;\n        return root.firstInstance ||\n            (typeof root.instance === "function" ? root.instance() : null);\n    };\n\n    let client = getClient();\n    while (\n        (!client || String(client.loadingStatus || "") !== "Ready") &&\n        Date.now() < deadline\n    ) {\n        await sleep(250);\n        client = getClient();\n    }\n\n    if (!client) {\n        return JSON.stringify({\n            ok: false,\n            error: "ChatGPT 配置服务未能启动。",\n            origin: location.origin,\n            href: location.href,\n            hasStatsigRoot: Boolean(getRoot())\n        });\n    }\n\n    if (String(client.loadingStatus || "") !== "Ready") {\n        return JSON.stringify({\n            ok: false,\n            error: "等待 ChatGPT 配置服务超过 60 秒，尚未就绪。",\n            origin: location.origin,\n            href: location.href,\n            htmlLang: document.documentElement.lang,\n            statsigStatus: client.loadingStatus\n        });\n    }\n\n    step = "读取配置";\n    const context = client.getContext();\n    const currentCacheKey = String(client.dataAdapter._getCacheKey(context.user));\n\n    step = "读取缓存";\n    const allCacheKeys = Object.keys(localStorage)\n        .filter(key => key.startsWith(cachePrefix));\n    const staleCacheKeys = allCacheKeys\n        .filter(key => key !== currentCacheKey);\n\n    step = "读取语言开关";\n    const layer = client.getLayer(targetLayer, { disableExposureLog: true });\n    const liveEnableI18n = layer ? layer.get("enable_i18n", null) : null;\n    enabled = liveEnableI18n === true ? "已开启" : liveEnableI18n === false ? "未开启" : "未知";\n    step = "读取当前缓存";\n    const currentCacheValue = localStorage.getItem(currentCacheKey);\n\n    if (inspectOnly) {\n        return JSON.stringify({\n            ok: true,\n            mode: "inspect",\n            origin: location.origin,\n            href: location.href,\n            htmlLang: document.documentElement.lang,\n            statsigStatus: client.loadingStatus,\n            currentCacheKey,\n            currentCacheKeyExists: currentCacheValue !== null,\n            allCacheKeys,\n            staleCacheKeys,\n            patchAllExisting,\n            liveEnableI18n\n        });\n    }\n\n    const isRecord = value => value !== null && typeof value === "object" && !Array.isArray(value);\n    const hasOwn = (value, key) => isRecord(value) && Object.prototype.hasOwnProperty.call(value, key);\n    // Match the SDK\'s V1/V2 layer lookup. A raw name takes precedence over its hash.\n    const layerName = value => value?.layer_configs?.[targetLayer] != null ? targetLayer :\n        value?.layer_configs?.[targetLayerHash] != null ? targetLayerHash : targetLayer;\n    const findCachedI18nValue = value => {\n        const entry = value?.layer_configs?.[layerName(value)];\n        if (entry == null) return null;\n        return value?.response_format === "init-v2" ? value.values?.[entry?.v] : entry?.value;\n    };\n    const validRecord = (record, value) => hasOwn(record, "source") &&\n        typeof record.data === "string" && value?.has_updates === true;\n\n    const patchExistingLayer = value => {\n        const name = layerName(value);\n        const entry = value.layer_configs?.[name];\n        const previous = findCachedI18nValue(value);\n        if (!hasOwn(previous, "enable_i18n") && noBootstrap) return false;\n        value.has_updates = true;\n        if (previous?.enable_i18n === true) return true;\n        // Do not mutate another evaluation sharing a V2 value index.\n        const next = { ...(isRecord(previous) ? previous : {}), enable_i18n: true };\n        if (!hasOwn(next, "locale_source")) next.locale_source = "SYSTEM";\n        value.layer_configs = isRecord(value.layer_configs) ? value.layer_configs : {};\n        if (value.response_format === "init-v2") {\n            value.values = isRecord(value.values) ? value.values : {};\n            const references = [\n                ...Object.values(value.layer_configs),\n                ...Object.values(value.dynamic_configs || {})\n            ].filter(item => item?.v != null).map(item => String(item.v));\n            let index = entry?.v != null ? String(entry.v) : null;\n            if (index === null || !hasOwn(value.values, index) ||\n                    references.filter(reference => reference === index).length > 1) {\n                let free = 0;\n                while (hasOwn(value.values, String(free)) || references.includes(String(free))) free += 1;\n                index = String(free);\n            }\n            value.values[index] = next;\n            value.layer_configs[name] = {\n                ...(isRecord(entry) ? entry : { r: "codex-current-key", s: [], is_device_based: true }),\n                v: index\n            };\n        } else {\n            value.layer_configs[name] = {\n                ...(isRecord(entry) ? entry : {\n                    name: targetLayer, rule_id: "codex-current-key", secondary_exposures: [],\n                    undelegated_secondary_exposures: [], explicit_parameters: [], is_device_based: true\n                }),\n                value: next\n            };\n        }\n        return true;\n    };\n\n    const minimalPayload = () => ({\n        has_updates: true, response_format: "init-v2", time: Date.now(),\n        feature_gates: {}, dynamic_configs: {}, layer_configs: {}, values: {},\n        param_stores: {}, sdk_flags: {}, exposures: {}\n    });\n    let wrapper = null, payload = null;\n    if (currentCacheValue !== null) {\n        try {\n            const candidate = JSON.parse(currentCacheValue);\n            const candidatePayload = typeof candidate?.data === "string" ? JSON.parse(candidate.data) : candidate?.data;\n            if (isRecord(candidate) && isRecord(candidatePayload)) {\n                wrapper = candidate;\n                payload = candidatePayload;\n            }\n        } catch { /* Recover from an unreadable cache using the current configuration. */ }\n    }\n    step = "准备语言配置";\n    let seededFrom = payload ? "current-cache" : null;\n    if (payload) source = "已有缓存";\n    if (!payload && context.values && context.values.has_updates === true) {\n        source = "当前配置";\n        payload = JSON.parse(JSON.stringify(context.values));\n        seededFrom = "context-values";\n    }\n    if (!payload && !noBootstrap) {\n        payload = minimalPayload();\n        seededFrom = "minimal-bootstrap";\n        source = "补建缓存";\n    }\n    if (!payload) {\n        return JSON.stringify({\n            ok: false, error: "当前语言缓存不存在，且未启用补建缓存。",\n            currentCacheKey, allCacheKeys, staleCacheKeys, liveEnableI18n\n        });\n    }\n\n    const alreadyEnabled = validRecord(wrapper, payload) &&\n        (wrapper.stableID == null || wrapper.stableID === context.stableID) &&\n        findCachedI18nValue(payload)?.enable_i18n === true;\n\n    const saveCurrent = () => {\n        step = "序列化配置";\n        wrapper = wrapper || {};\n        wrapper.source = wrapper.source || "Bootstrap";\n        wrapper.data = JSON.stringify(payload);\n        wrapper.receivedAt = Date.now();\n        wrapper.stableID = context.stableID ?? wrapper.stableID ?? null;\n        wrapper.fullUserHash = wrapper.fullUserHash ?? null;\n        const serialized = JSON.stringify(wrapper);\n        length = serialized.length; // UTF-16 code units, not bytes\n        step = "写入当前缓存";\n        localStorage.setItem(currentCacheKey, serialized);\n    };\n\n    if (!alreadyEnabled) {\n        if (!patchExistingLayer(payload)) {\n            return JSON.stringify({\n                ok: false, error: "当前缓存没有语言开关，且未启用补建缓存。",\n                currentCacheKey, allCacheKeys, staleCacheKeys, liveEnableI18n\n            });\n        }\n        try {\n            saveCurrent();\n        } catch (error) {\n            // Storage.setItem is atomic. Only an originally empty slot can safely fall back.\n            if (error?.name !== "QuotaExceededError" || currentCacheValue !== null ||\n                    seededFrom !== "context-values" || noBootstrap) throw error;\n            const firstLength = length;\n            wrapper = null;\n            payload = minimalPayload();\n            seededFrom = "minimal-bootstrap";\n            source = "补建缓存";\n            patchExistingLayer(payload);\n            try {\n                saveCurrent();\n            } catch {\n                // Keep the original quota failure and its diagnostics if the fallback also fails.\n                source = "当前配置";\n                length = firstLength;\n                step = "写入当前缓存";\n                throw error;\n            }\n        }\n    }\n\n    step = "回读当前缓存";\n    const savedWrapper = JSON.parse(localStorage.getItem(currentCacheKey));\n    const savedPayload = typeof savedWrapper?.data === "string" ? JSON.parse(savedWrapper.data) : null;\n    const savedValue = validRecord(savedWrapper, savedPayload) &&\n        (savedWrapper.stableID == null || savedWrapper.stableID === context.stableID)\n        ? findCachedI18nValue(savedPayload) : null;\n\n    step = "检查旧缓存";\n    const staleCacheResults = [];\n    let staleCachesModified = 0;\n\n    if (patchAllExisting) {\n        for (const staleKey of staleCacheKeys) {\n            try {\n                const staleRaw = localStorage.getItem(staleKey);\n                if (staleRaw === null) {\n                    staleCacheResults.push({\n                        key: staleKey,\n                        status: "missing-during-update"\n                    });\n                    continue;\n                }\n\n                const staleWrapper = JSON.parse(staleRaw);\n                const stalePayload = typeof staleWrapper?.data === "string"\n                    ? JSON.parse(staleWrapper.data) : staleWrapper?.data;\n                if (!isRecord(staleWrapper) || !isRecord(stalePayload)) {\n                    staleCacheResults.push({ key: staleKey, status: "invalid" });\n                    continue;\n                }\n                const beforeValue = findCachedI18nValue(stalePayload);\n                const wasTrue = beforeValue?.enable_i18n === true;\n                let status = "already-true";\n                if (!wasTrue || !validRecord(staleWrapper, stalePayload)) {\n                    if (!patchExistingLayer(stalePayload)) {\n                        staleCacheResults.push({ key: staleKey, status: "layer-missing-bootstrap-disabled" });\n                        continue;\n                    }\n                    status = beforeValue == null ? "layer-inserted" : "patched";\n                    staleWrapper.source = staleWrapper.source || "Bootstrap";\n                    staleWrapper.data = JSON.stringify(stalePayload);\n                    staleWrapper.receivedAt = Date.now();\n                    localStorage.setItem(staleKey, JSON.stringify(staleWrapper));\n                    staleCachesModified += 1;\n                }\n\n                const afterValue = findCachedI18nValue(stalePayload);\n                staleCacheResults.push({\n                    key: staleKey,\n                    status,\n                    cachedEnableI18n: afterValue?.enable_i18n ?? null\n                });\n            }\n            catch (error) {\n                staleCacheResults.push({\n                    key: staleKey,\n                    status: "error",\n                    error: error?.name === "QuotaExceededError" ? "QuotaExceededError" : "旧缓存更新失败"\n                });\n            }\n        }\n    }\n\n    const finalCacheKeys = Object.keys(localStorage)\n        .filter(key => key.startsWith(cachePrefix))\n        .sort();\n\n    return JSON.stringify({\n        ok: Boolean(savedValue && savedValue.enable_i18n === true),\n        mode: "write",\n        origin: location.origin,\n        href: location.href,\n        htmlLang: document.documentElement.lang,\n        statsigStatus: client.loadingStatus,\n        currentCacheKey,\n        currentCacheKeyExists: currentCacheValue !== null,\n        seededFrom,\n        currentCacheWritten: !alreadyEnabled,\n        liveEnableI18n,\n        cachedEnableI18n: savedValue?.enable_i18n ?? null,\n        cachedLocaleSource: savedValue?.locale_source ?? null,\n        allCacheKeys: finalCacheKeys,\n        staleCacheKeys,\n        patchAllExisting,\n        staleCachesModified: staleCachesModified > 0,\n        staleCacheModifiedCount: staleCachesModified,\n        staleCacheResults\n    });\n    } catch (error) {\n        const name = error?.name;\n        const kind = ["QuotaExceededError", "SecurityError", "SyntaxError", "TypeError",\n            "RangeError", "ReferenceError", "InvalidStateError", "DataError", "Error"]\n            .includes(name) ? name : "未知异常";\n        return JSON.stringify({ ok: false,\n            error: "页面异常 步骤=" + step + " 类型=" + kind + " 来源=" + source +\n                " 长度=" + length + " 开关=" + enabled });\n    }\n})()'
SNAPSHOT_EXPRESSION = '(async () => {\n    const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));\n    const deadline = Date.now() + __READY_TIMEOUT_MS__;\n    const waitForPage = __WAIT_FOR_PAGE__;\n    const targetLayer = "72216192";\n    const targetLayerHash = "4269166702";\n    const cachePrefix = "statsig.cached.evaluations.";\n    const getClient = () => {\n        const root = window.__STATSIG__ || globalThis.__STATSIG__;\n        return root?.firstInstance || (typeof root?.instance === "function" ? root.instance() : null);\n    };\n\n    // 只匹配当前窗口的固定界面控件，不返回页面文字、账号或输入内容。\n    const pageState = () => {\n        try {\n            const controls = Array.from(document.querySelectorAll(\'button,a,[role="button"],h1,h2,[role="heading"]\'))\n                .filter(element => {\n                    if (!element.getClientRects().length || element.closest(\'[hidden],[aria-hidden="true"]\')) return false;\n                    if (typeof element.checkVisibility === "function") {\n                        return element.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true });\n                    }\n                    const style = getComputedStyle(element);\n                    return style.visibility === "visible" && style.opacity !== "0";\n                });\n            const hasLabel = pattern => controls.some(element =>\n                pattern.test((element.getAttribute(\'aria-label\') || \'\').trim()) ||\n                pattern.test((element.innerText || \'\').trim()));\n            if (hasLabel(/^(登录\\s*ChatGPT|继续登录)$/)) return { pageState: "signin", pageChinese: true };\n            if (hasLabel(/^(Sign in to ChatGPT|Log in to ChatGPT|Continue to sign in)$/)) return { pageState: "signin", pageChinese: false };\n            if (hasLabel(/^(你从事什么工作[？?]?|欢迎使用 ChatGPT 桌面版|哪一项最能描述你的工作[？?]?)$/)) return { pageState: "onboarding", pageChinese: true };\n            if (hasLabel(/^(What kind of work.*|Welcome to ChatGPT desktop)$/)) return { pageState: "onboarding", pageChinese: false };\n            if (document.querySelector(\'textarea,[contenteditable="true"]\')) {\n                if (hasLabel(/^新聊天$/)) return { pageState: "main", pageChinese: true };\n                if (hasLabel(/^New chat$/)) return { pageState: "main", pageChinese: false };\n            }\n        } catch { /* A changed page layout must not invalidate the cache read. */ }\n        return { pageState: "unknown", pageChinese: null };\n    };\n\n    try {\n        let previousClient = null, previousKey = null, stableSince = 0;\n        let pageDeadline = null;\n        while (Date.now() < deadline) {\n            const client = getClient();\n            if (!client || client.loadingStatus !== "Ready") {\n                previousClient = null;\n                await sleep(250);\n                continue;\n            }\n            const context = client.getContext();\n            const currentCacheKey = String(client.dataAdapter._getCacheKey(context.user));\n            if (client !== previousClient || currentCacheKey !== previousKey) {\n                previousClient = client;\n                previousKey = currentCacheKey;\n                stableSince = Date.now();\n                pageDeadline = null;\n            }\n            if (Date.now() - stableSince < 3000) {\n                await sleep(250);\n                continue;\n            }\n            const raw = localStorage.getItem(currentCacheKey);\n            let cachedEnableI18n = null, cacheValid = false;\n            if (raw !== null) {\n                let wrapper, payload;\n                try {\n                    wrapper = JSON.parse(raw);\n                    payload = typeof wrapper.data === "string" ? JSON.parse(wrapper.data) : wrapper.data;\n                } catch {\n                    return JSON.stringify({ ok: false, error: "当前语言缓存无法解析，无法确认中文设置。" });\n                }\n                cacheValid = wrapper != null && typeof wrapper === "object" &&\n                    Object.prototype.hasOwnProperty.call(wrapper, "source") &&\n                    typeof wrapper.data === "string" && payload?.has_updates === true &&\n                    (wrapper.stableID == null || wrapper.stableID === context.stableID);\n                const layers = payload?.layer_configs;\n                const entry = layers?.[targetLayer] ?? layers?.[targetLayerHash];\n                const value = payload?.response_format === "init-v2"\n                    ? (entry?.v != null ? payload.values?.[String(entry.v)] : null) : entry?.value;\n                cachedEnableI18n = typeof value?.enable_i18n === "boolean" ? value.enable_i18n : null;\n            }\n            const layer = client.getLayer(targetLayer, { disableExposureLog: true });\n            const liveFlag = layer?.get("enable_i18n", null);\n            const liveEnableI18n = typeof liveFlag === "boolean" ? liveFlag : null;\n            const failure = raw === null ? "当前语言缓存缺失" :\n                !cacheValid ? "当前语言缓存未通过配置有效性检查" :\n                cachedEnableI18n !== true ? "当前缓存的目标语言开关未开启" :\n                liveEnableI18n !== true ? "运行中的语言开关未开启" : null;\n            const snapshot = {\n                ok: true, currentCacheKey, currentCacheKeyExists: raw !== null,\n                cacheValid, cachedEnableI18n, liveEnableI18n, failure, verified: failure === null,\n                allCacheKeys: Object.keys(localStorage).filter(key => key.startsWith(cachePrefix)).sort(),\n                htmlLang: String(document.documentElement.lang || ""), statsigStatus: client.loadingStatus,\n                ...pageState()\n            };\n            if (!waitForPage || failure !== null || snapshot.pageChinese === true) return JSON.stringify(snapshot);\n            // 已验证缓存及运行开关，只等待界面渲染，不为此重复写入。\n            pageDeadline ??= Math.min(deadline - 1500, Date.now() + 45000);\n            if (Date.now() >= pageDeadline) return JSON.stringify(snapshot);\n            await sleep(Math.min(1000, pageDeadline - Date.now()));\n        }\n        return JSON.stringify({ ok: false, error: "等待 ChatGPT 配置服务及当前缓存键稳定超时。" });\n    } catch (error) {\n        const kind = ["Error", "TypeError", "SyntaxError", "SecurityError", "RangeError"].includes(error?.name) ? error.name : "未知异常";\n        return JSON.stringify({ ok: false, error: "读取 ChatGPT 当前语言缓存时发生异常：" + kind });\n    }\n})()'

# UseGoodAI：保留上游 WebSocket 协议；共享截止时间，所有等待每 5 秒显示中文进度。
@contextmanager
def progress(stage):
    print(stage + '……', flush=True)
    started = time.monotonic()
    done = threading.Event()
    def report():
        while not done.wait(5):
            print(f'{stage}，已等待 {int(time.monotonic() - started)} 秒……', flush=True)
    worker = threading.Thread(target=report, daemon=True)
    worker.start()
    try:
        yield
    finally:
        done.set()
        worker.join()


def remaining(deadline):
    seconds = deadline - time.monotonic()
    if seconds <= 0:
        raise TimeoutError('等待 ChatGPT 超时，已停止等待。')
    return seconds


def recv_exact(s, count, deadline):
    data = b""
    while len(data) < count:
        s.settimeout(remaining(deadline))
        chunk = s.recv(count - len(data))
        if not chunk: raise RuntimeError("调试连接意外关闭")
        data += chunk
    return data


class PageChanged(RuntimeError):
    pass


def evaluate(url, expression, timeout):
    u = urlsplit(url)
    if u.scheme != 'ws' or u.hostname not in ('127.0.0.1', 'localhost'):
        raise RuntimeError('拒绝连接非本机调试地址')
    deadline = time.monotonic() + timeout
    with socket.create_connection(('127.0.0.1', u.port), timeout=min(10, remaining(deadline))) as s:
        s.settimeout(remaining(deadline))
        key = base64.b64encode(os.urandom(16)).decode()
        path = u.path + (('?' + u.query) if u.query else '')
        request = (f'GET {path} HTTP/1.1\r\nHost: 127.0.0.1:{u.port}\r\n'
                   f'Upgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: {key}\r\n'
                   'Sec-WebSocket-Version: 13\r\n\r\n')
        s.sendall(request.encode())
        header = b''
        while not header.endswith(b'\r\n\r\n'):
            header += recv_exact(s, 1, deadline)
            if len(header) > 16384: raise RuntimeError('WebSocket 响应过长')
        expected = base64.b64encode(hashlib.sha1((key+'258EAFA5-E914-47DA-95CA-C5AB0DC85B11').encode()).digest()).decode()
        if not header.startswith(b'HTTP/1.1 101') or expected.lower() not in header.decode('latin1').lower():
            raise RuntimeError('WebSocket 握手失败')
        def send(op, payload):
            n=len(payload); mask=os.urandom(4)
            length=bytes([0x80|n]) if n<126 else (bytes([0xfe])+struct.pack('!H',n) if n<65536 else bytes([0xff])+struct.pack('!Q',n))
            frame = bytes([0x80|op])+length+mask+bytes(v^mask[i%4] for i,v in enumerate(payload))
            s.settimeout(remaining(deadline))
            s.sendall(frame)
        msg=json.dumps({'id':1,'method':'Runtime.evaluate','params':{'expression':expression,'awaitPromise':True,'returnByValue':True}}).encode()
        send(1,msg); fragments=b''
        while True:
            a,b=recv_exact(s,2,deadline); n=b&127
            if n==126: n=struct.unpack('!H',recv_exact(s,2,deadline))[0]
            elif n==127: n=struct.unpack('!Q',recv_exact(s,8,deadline))[0]
            if n>16*1024*1024: raise RuntimeError('调试响应过大')
            mask=recv_exact(s,4,deadline) if b&128 else None
            data=recv_exact(s,n,deadline)
            if mask: data=bytes(v^mask[i%4] for i,v in enumerate(data))
            op=a&15
            if op==8: raise RuntimeError('调试连接已关闭')
            if op==9: send(10,data); continue
            if op not in (0,1): continue
            fragments+=data
            if not a&128: continue
            response=json.loads(fragments); fragments=b''
            if response.get('id') != 1: continue
            if 'error' in response:
                message = str(response['error'].get('message', ''))
                if re.search('Execution context was destroyed|Cannot find context with specified id|Inspected target navigated or closed', message):
                    raise PageChanged('ChatGPT 页面正在切换。')
                raise RuntimeError('ChatGPT 调试调用未完成。')
            result=response['result']
            if 'exceptionDetails' in result: raise RuntimeError('ChatGPT 页面脚本未能执行。')
            return json.loads(result['result']['value'])

# UseGoodAI：复用原 chinese.py 的关闭逻辑：SIGTERM 等 5 秒，再 SIGKILL 并复查。
def run(*arguments, timeout=20):
    return subprocess.run(arguments, capture_output=True, text=True, timeout=timeout)

def process_snapshot():
    result = run("/bin/ps", "-ww", "-axo", "pid=,ppid=,uid=,stat=,comm=")
    result.check_returncode()
    return {
        int(pid): (int(parent), int(uid), state, name)
        for line in result.stdout.splitlines()
        if len(parts := line.strip().split(None, 4)) == 5
        for pid, parent, uid, state, name in [parts]
    }

def matching(rows, executable):
    return {
        pid for pid, (_, uid, state, path) in rows.items()
        if uid == os.getuid() and not state.startswith("Z") and path == str(executable)
    }

def running(executable):
    return matching(process_snapshot(), executable)

def own_ancestors(rows):
    current = os.getpid()
    ancestors = set()
    while current in rows and current not in ancestors:
        ancestors.add(current)
        current = rows[current][0]
    return ancestors

def signal_matching(executable, pids, kind):
    for pid in running(executable).intersection(pids):
        try:
            os.kill(pid, kind)
        except ProcessLookupError:
            pass

def wait_until(action, timeout):
    end = time.monotonic() + timeout
    while True:
        result = action()
        if result:
            return result
        if time.monotonic() >= end:
            return None
        time.sleep(0.25)

def stop(executable, pids):
    if not pids:
        return
    # Same TERM, wait, KILL and recheck sequence as the project's Mac installer.
    signal_matching(executable, pids, signal.SIGTERM)
    if wait_until(lambda: not (running(executable) & pids), 5):
        return
    signal_matching(executable, pids, signal.SIGKILL)
    if not wait_until(lambda: not (running(executable) & pids), 2):
        raise RuntimeError("ChatGPT 未能退出，请从应用菜单彻底退出后重试。")


# UseGoodAI：主程序退出后，复用同一 TERM/KILL 顺序收尾已确认属于该应用的后台进程。
# 以当前用户、真实可执行文件及父子关系限定范围，不按 codex 名称结束终端程序。
def stop_desktop(executable, pids):
    prefix = os.path.dirname(os.path.dirname(str(executable))) + os.sep
    owned = {}

    def remaining_owned():
        rows = process_snapshot()
        parents = set(pids) | set(owned)
        changed = True
        while changed:
            changed = False
            for pid, (parent, uid, state, path) in rows.items():
                if uid != os.getuid() or state.startswith('Z') or not path.startswith(prefix):
                    continue
                # Crashpad detaches from its parent. This exact bundled diagnostic
                # executable belongs to the App; it is not an interactive CLI.
                diagnostic = os.path.basename(path) == 'browser_crashpad_handler'
                if pid not in parents and parent not in parents and not diagnostic:
                    continue
                if pid in owned and owned[pid] != path:
                    continue
                owned[pid] = path
                if pid not in parents:
                    parents.add(pid)
                    changed = True
        return {pid: path for pid, path in owned.items()
                if pid in rows and rows[pid][1] == os.getuid()
                and not rows[pid][2].startswith('Z') and rows[pid][3] == path}

    remaining_owned()
    # UseGoodAI：Mac 压力测试中停页面等 2 秒仍出现缓存校验错误；先请求 App 正常退出，
    # 复用原 TERM/KILL 清理兜底。正常退出失败时只报错，不确认保存成功。
    quit_failed = False
    if running(executable).intersection(pids):
        app_path = os.path.dirname(os.path.dirname(os.path.dirname(str(executable))))
        try:
            result = run('/usr/bin/osascript', '-e',
                         'on run argv\ntell application (item 1 of argv) to quit\nend run', app_path)
        except (OSError, subprocess.TimeoutExpired):
            result = None
        quit_failed = (result is None or result.returncode != 0 or
                       not wait_until(lambda: not running(executable).intersection(pids), 5))
    active = remaining_owned()
    renderers = {pid: path for pid, path in active.items()
                 if '--type=renderer' in run('/bin/ps', '-ww', '-p', str(pid), '-o', 'command=').stdout.split()}
    for path in set(renderers.values()):
        signal_matching(path, {pid for pid, owner in renderers.items() if owner == path}, signal.SIGKILL)
    if renderers:
        time.sleep(2)
    stop(executable, pids)
    if not wait_until(lambda: not remaining_owned(), 2):
        leftovers = remaining_owned()
        for path in sorted(set(leftovers.values())):
            stop(path, {pid for pid, owner in leftovers.items() if owner == path})
    if remaining_owned():
        raise RuntimeError('ChatGPT 的后台进程尚未退出，请退出后重试。')
    if quit_failed:
        raise RuntimeError('ChatGPT 未能正常退出，本次无法确认语言缓存已保存。')

def debug_pids(executable, port, pids=None):
    flag = f"--remote-debugging-port={port}"
    if pids is None:
        pids = running(executable)
    return {
        pid for pid in pids
        if flag in run("/bin/ps", "-ww", "-p", str(pid), "-o", "command=").stdout.split()
    }

def get_target(port, timeout):
    deadline=time.monotonic()+timeout
    # 本机连接不经过用户的 HTTP 代理。
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    while time.monotonic()<deadline:
        try:
            with opener.open(f'http://127.0.0.1:{port}/json/list',timeout=min(2, remaining(deadline))) as response: targets=json.load(response)
            pages=[x for x in targets if x.get('type')=='page' and x.get('url','').startswith('app://') and x.get('webSocketDebuggerUrl')]
            pages.sort(key=lambda x:not x['url'].startswith('app://-/index.html'))
            if pages: return pages[0]
        except (OSError,ValueError): pass
        time.sleep(min(.5, remaining(deadline)))
    raise RuntimeError('未发现 ChatGPT 调试页面。')


# UseGoodAI：只对已确认的页面切换重查页面，不重复执行主动刷新；与 Windows 修复一致。
def call(port, expression, timeout):
    deadline = time.monotonic() + timeout
    while True:
        target = get_target(port, remaining(deadline))
        try:
            return evaluate(target['webSocketDebuggerUrl'], expression, remaining(deadline))
        except PageChanged:
            if expression == 'location.reload(); "reload-requested"':
                raise
            print('ChatGPT 页面正在切换，正在重新连接……', flush=True)
            time.sleep(min(.5, remaining(deadline)))


def current_snapshot(port, wait_for_page=False):
    expression = SNAPSHOT_EXPRESSION.replace('__READY_TIMEOUT_MS__', '60000').replace(
        '__WAIT_FOR_PAGE__', 'true' if wait_for_page else 'false')
    stage = '正在核对重开后的语言缓存和界面' if wait_for_page else '正在检查当前语言缓存'
    with progress(stage):
        snapshot = call(port, expression, 90)
    if not snapshot.get('ok'):
        raise RuntimeError(snapshot.get('error', '未能读取 ChatGPT 当前语言缓存。'))
    return snapshot


def confirm_cache(port):
    try:
        call(port, 'location.reload(); "reload-requested"', 5)
    except (OSError, RuntimeError, ValueError):
        pass
    time.sleep(.75)
    return current_snapshot(port)


def assert_storage_healthy():
    support = Path.home() / 'Library' / 'Application Support' / 'Codex'
    for log in support.rglob('Local Storage/leveldb/LOG'):
        if re.search(r'Corruption:|IO error:', log.read_text(errors='replace')):
            raise RuntimeError('ChatGPT 的本地缓存数据库报告损坏，本次无法确认中文设置已保存。现有数据已保留。')


def choose_port(port=0):
    with socket.socket() as probe:
        try:
            probe.bind(('127.0.0.1', port))
            return probe.getsockname()[1]
        except OSError:
            raise RuntimeError('本机调试端口已被占用。')


def start_debug(app, executable, timeout, port):
    if running(executable):
        raise RuntimeError('ChatGPT 被其他程序重新打开，请退出后再运行。')
    print('正在临时打开 ChatGPT 以检查语言缓存，完成后会自动关闭……', flush=True)
    subprocess.Popen(['/usr/bin/open', '-a', app, '--args', f'--remote-debugging-port={port}',
                      f'--remote-allow-origins=http://127.0.0.1:{port}'],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with progress('正在等待 ChatGPT 页面'):
        get_target(port, timeout)


def close_debug(executable, port):
    prior_mask = signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGINT, signal.SIGHUP, signal.SIGTERM})
    try:
        with progress('正在保存语言缓存并关闭 ChatGPT'):
            if port:
                wait_until(lambda: debug_pids(executable, port), 3)
            stop_desktop(executable, running(executable))
    finally:
        signal.pthread_sigmask(signal.SIG_SETMASK, prior_mask)


def write_cache(port, expression):
    with progress('正在等待 ChatGPT 配置服务加载'):
        result = call(port, expression, 90)
    if not result.get('ok'):
        raise RuntimeError(result.get('error', '语言缓存写入失败。'))
    source = {'current-cache': '已有缓存', 'context-values': '当前配置', 'minimal-bootstrap': '补建缓存'}
    print('缓存来源：' + source.get(result.get('seededFrom'), '当前缓存'), flush=True)
    print('语言缓存已写入。' if result.get('currentCacheWritten') else '当前语言缓存已开启，无需重复写入。', flush=True)
    return result


def repair_cache(app, executable, args):
    expression = EXPRESSION.replace('__INSPECT_ONLY__', 'false').replace('__NO_BOOTSTRAP__', 'false').replace(
        '__PATCH_ALL_EXISTING__', 'true').replace('__READY_TIMEOUT_MS__', '60000')
    port = choose_port(args.port)
    failed_checks = set()
    failure = None
    try:
        start_debug(app, executable, args.timeout, port)
        result = write_cache(port, expression)
        for round_number in range(1, 4):
            print('正在刷新页面，检查当前语言缓存……', flush=True)
            before = confirm_cache(port)
            if before['verified']:
                print('刷新检查通过，当前语言开关已开启。', flush=True)
            else:
                print(f"刷新检查：{before['failure']}，将在完整重开后复核。", flush=True)
            assert_storage_healthy()
            close_debug(executable, port)
            print(f'正在进行第 {round_number}/3 轮完整重开检查……', flush=True)
            port = choose_port()
            start_debug(app, executable, args.timeout, port)
            latest = current_snapshot(port, wait_for_page=True)
            assert_storage_healthy()
            same_key = latest['currentCacheKey'] == result['currentCacheKey']
            print('重开后的缓存键：' + ('一致' if same_key else '已变化'), flush=True)
            if latest['verified']:
                print('完整重开检查通过，当前缓存和运行中的中文开关均已确认。', flush=True)
                if latest['pageState'] == 'signin':
                    print('本次验证范围为登录页。请先完成接入，再运行一次中文化。', flush=True)
                if latest['pageChinese'] is not True:
                    print('中文开关已确认，界面语言尚待确认。', flush=True)
                return
            print(f"第 {round_number}/3 轮重开检查：{latest['failure']}。", flush=True)
            failure_key = (latest['currentCacheKey'], latest['failure'])
            if round_number == 3 or failure_key in failed_checks:
                raise RuntimeError(f"完整重开后未能确认中文设置：{latest['failure']}。")
            failed_checks.add(failure_key)
            print('正在为实际生效的缓存键补写语言设置……', flush=True)
            result = write_cache(port, expression)
    except BaseException as error:
        failure = error
        raise
    finally:
        try:
            close_debug(executable, port)
            if failure is None:
                assert_storage_healthy()
        except BaseException as cleanup_error:
            if failure is None:
                raise
            print(f'清理时未能确认 ChatGPT 已退出（{type(cleanup_error).__name__}）。', file=sys.stderr, flush=True)


def main():
    ap=argparse.ArgumentParser(description='为 macOS ChatGPT 写入中文功能开关缓存')
    ap.add_argument('--app', default='/Applications/ChatGPT.app', help='ChatGPT 应用路径')
    ap.add_argument('--port', type=int, default=0, help='本机调试端口（默认随机空闲端口）')
    ap.add_argument('--timeout', type=int, default=60, help='等待应用启动的秒数（默认 60）')
    args=ap.parse_args()
    if sys.platform!='darwin': raise RuntimeError('此工具仅支持 macOS。')
    if not 0<=args.port<=65535 or args.timeout<5: raise RuntimeError('端口或等待时间无效。')
    app=os.path.realpath(os.path.expanduser(args.app))
    exe=os.path.join(app,'Contents/MacOS/ChatGPT')
    if not os.path.isfile(exe): raise RuntimeError('找不到 ChatGPT 应用：'+app)
    info=run('/usr/libexec/PlistBuddy','-c','Print :CFBundleIdentifier',os.path.join(app,'Contents/Info.plist'))
    if info.stdout.strip()!='com.openai.codex': raise RuntimeError('此应用不是支持的官方 ChatGPT 桌面版。')
    rows=process_snapshot()
    original=matching(rows,exe)
    if original.intersection(own_ancestors(rows)):
        raise RuntimeError('请在 ChatGPT 外部的终端运行。')
    with progress('正在关闭 ChatGPT'):
        stop_desktop(exe,original)
    repair_cache(app, exe, args)
    print('[成功] 当前状态的中文缓存已通过完整重开验证，ChatGPT 已关闭。请自己重新打开 ChatGPT。', flush=True)


def interrupted(_signum, _frame):
    raise KeyboardInterrupt()


if __name__=='__main__':
    signal.signal(signal.SIGHUP,interrupted)
    signal.signal(signal.SIGTERM,interrupted)
    try: main()
    except (Exception, KeyboardInterrupt) as e:
        reason = str(e)
        if isinstance(e, KeyboardInterrupt): reason = '运行已中断。'
        elif isinstance(e, TimeoutError): reason = '等待 ChatGPT 超时，已停止等待。'
        elif not re.search('[一-鿿]', reason): reason = '运行未完成，请退出 ChatGPT 后重试。'
        print('[失败] '+reason,file=sys.stderr,flush=True)
        sys.exit(1)
USEGOODAI_CODEX_CHINESE_PYTHON
