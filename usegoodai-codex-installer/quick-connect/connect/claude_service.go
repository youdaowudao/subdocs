package connect

import (
	"context"
	"strings"
)

// ClaudeStopResult tells whether Claude Desktop was running and whether it
// could be closed.
type ClaudeStopResult struct {
	Found bool
	Left  bool
}

// Messages for Claude Desktop and the Claude Code CLI.
const (
	MessageClaudeEmpty         = "还没有输入密钥。到 UseGoodAI 网站的「API 密钥」页选一个密钥，点「一键导入 Claude」；或复制密钥粘贴到上面，再点「一键连接」。"
	MessageClaudeNotInstalled  = "没检测到 Claude 桌面版。先点上面的「官网下载」安装（打不开官网就进 QQ 群在群文件下载），装好后再点「一键连接」。"
	MessageClaudeNoModel       = "未取得 Claude 模型列表，请联网后重新打开 Claude。"
	MessageClaudeClosed        = "请重新打开 Claude。"
	MessageClaudeNotClosed     = "没能自动关闭 Claude，请从右下角托盘彻底退出后重新打开，新建对话，发送“测试”。"
	MessageClaudeOpen          = "打开 Claude，新建对话，发送“测试”。"
	MessageClaudeRestored      = "已恢复官方登录，重新打开 Claude 后用官方账号登录。"
	MessageClaudeRestoredOpen  = "已恢复官方登录，但没能自动关闭 Claude，请从右下角托盘彻底退出后重新打开，用官方账号登录。"
	MessageClaudeCodeRestored  = "Claude Code CLI 也已取消 UseGoodAI 连接，新开终端运行 claude 后用官方账号登录。"
	MessageClaudeCodeConnected = "Claude Code 已接入，请重开终端。"
	MessageClaudeCodeFailed    = "Claude Code CLI 接入失败：%s。Claude 桌面版不受影响，可以再点一次「一键连接」。"
)

// ClaudeStatus reads the Claude card.
func (s *Service) ClaudeStatus() ClaudeStatus {
	return s.claudeStatus(s.Claude)
}

func (s *Service) claudeStatus(d ClaudeDesktop) ClaudeStatus {
	status, key := readClaudeStatus(d)
	if s.ClaudeCLI.Installed() {
		cliKey, ready := s.ClaudeCLI.localConfig()
		if !ready {
			cliKey = ""
		}
		cliKey = fullKey(cliKey)
		switch {
		case status.State == ClaudeNotInstalled:
			status.State = ClaudeNone
			if cliKey != "" {
				key = cliKey
				status.State = ClaudeUseGoodAI
				status.Key = MaskKey(key)
			}
		case status.State == ClaudeUseGoodAI && (cliKey == "" || cliKey != key):
			status = ClaudeStatus{State: ClaudeNone}
			key = ""
		}
	}
	if key != "" {
		status.Name = lookupName(s.NamesFile, key)
	}
	return status
}

// ConnectClaude configures the two installed clients independently. A
// missing model list enables Claude's own discovery on the next launch.
func (s *Service) ConnectClaude(ctx context.Context, raw, name string) Result {
	return s.connectClaude(ctx, raw, name, false, false)
}

func (s *Service) connectClaude(ctx context.Context, raw, name string, retry, automatic bool) Result {
	s.mu.Lock()
	defer s.mu.Unlock()
	desktop := s.Claude.resolve()
	response := func(tone, message string) Result { return s.resultWithClaude(tone, message, s.claudeStatus(desktop)) }
	key, ok := NormalizeKey(raw)
	if !ok {
		if key == "" {
			result := response(ToneError, MessageClaudeEmpty)
			result.Action = ActionOpenSite
			return result
		}
		return response(ToneError, MessageBadFormat)
	}
	hasDesktop := desktop.installation.family != ""
	cli := s.ClaudeCLI.Installed()
	if !hasDesktop && !cli && desktop.installation.err == nil {
		return response(ToneError, MessageClaudeNotInstalled)
	}
	var done, failed []string
	var warning string
	// Give model discovery and the optional usage hint one shared budget.
	infoCtx, stopInfo := context.WithTimeout(ctx, infoTimeout)
	defer stopInfo()
	var already bool
	if retry && hasDesktop && desktop.installation.err == nil {
		current, old := readClaudeStatus(desktop)
		already = current.State == ClaudeUseGoodAI && old == key
	}
	var models []string
	var checked KeyCheck
	if hasDesktop && desktop.installation.err == nil && !already {
		ids, _, status, code := listModels(infoCtx, s.Client, s.BaseURL, key)
		models = ClaudeDesktopModels(ids)
		if code != "" {
			checked = KeyCheck{State: KeyRejected, StatusCode: status, Code: code}
			if code == "INSUFFICIENT_BALANCE" {
				checked.State = KeyNoBalance
			}
			s.noteKeyStatus(key, checked)
		} else if len(models) == 0 {
			warning = MessageClaudeNoModel
		}
	}
	// Only reuse a locally discovered credential if neither endpoint
	// explicitly disqualified it. An explicit paste or website link wins.
	if automatic {
		if checked.Code == "" {
			checked = s.keyInfo(infoCtx, key)
		}
		if s.reusable(key) == "" {
			return Result{Tone: ToneWarning, Message: checked.notice(), Action: ActionOpenSite}
		}
	}
	if desktop.installation.err != nil {
		failed = append(failed, "Claude 桌面版检测失败："+reason(desktop.installation.err)+"。")
	} else if hasDesktop {
		if !already {
			stopped := ClaudeStopResult{}
			if s.StopClaude != nil {
				stopped = s.StopClaude()
			}
			if err := WriteClaudeDesktop(desktop, key, models, s.Now()); err != nil {
				failed = append(failed, "Claude 桌面版写入失败："+reason(err)+"。")
			} else if current, actual := readClaudeStatus(desktop); current.State != ClaudeUseGoodAI || actual != key {
				failed = append(failed, "Claude 桌面版配置读回不一致。")
			} else if stopped.Left {
				done = append(done, MessageClaudeNotClosed)
			} else {
				done = append(done, MessageClaudeClosed)
			}
		} else {
			done = append(done, "桌面版已接入。")
		}
	}
	desktopDone := hasDesktop && len(failed) == 0
	if cli {
		if s.ClaudeCLI.ConnectedWith(key) {
			if !hasDesktop || len(failed) > 0 {
				done = append(done, "Claude Code 已接入。")
			}
		} else if err := WriteClaudeCode(s.ClaudeCLI, key, s.Now()); err != nil {
			failed = append(failed, "Claude Code CLI 接入失败："+reason(err)+"。")
		} else if !s.ClaudeCLI.ConnectedWith(key) {
			failed = append(failed, "Claude Code 配置读回不一致。")
		} else {
			done = append(done, MessageClaudeCodeConnected)
		}
	}
	if len(done) > 0 && name != "" {
		_ = rememberName(s.NamesFile, key, name)
	}
	if len(failed) > 0 {
		tone := ToneError
		if len(done) > 0 {
			tone = ToneWarning
		}
		if checked.Code != "" {
			done = append(done, checked.notice())
		}
		result := response(tone, strings.Join(append(failed, done...), ""))
		result.desktopDone = desktopDone
		return result
	}
	if !automatic && checked.Code == "" {
		checked = s.keyInfo(infoCtx, key)
	}
	if msg := checked.notice(); msg != "" {
		warning = msg
	}
	tone := ToneSuccess
	if warning != "" {
		tone = ToneWarning
	}
	r := response(tone, warning+strings.Join(done, ""))
	r.Imported = true
	return r
}

// RestoreClaude switches Claude Desktop back to the official login and
// closes it.
func (s *Service) RestoreClaude() Result {
	s.mu.Lock()
	defer s.mu.Unlock()
	desktop := s.Claude.resolve()
	response := func(tone, message string) Result {
		return s.resultWithClaude(tone, message, s.claudeStatus(desktop))
	}
	if desktop.installation.err != nil {
		return response(ToneError, "Claude 桌面版检测失败："+desktop.installation.err.Error()+"。配置没有改动，请重试。")
	}
	left := s.StopClaude != nil && s.StopClaude().Left
	if err := RestoreClaudeDesktop(desktop, s.Now()); err != nil {
		return response(ToneError, "恢复官方登录失败："+reason(err)+"。原配置没有改动，可以重试。")
	}
	tone, message := ToneSuccess, MessageClaudeRestored
	if left {
		tone, message = ToneWarning, MessageClaudeRestoredOpen
	}
	cli, err := RestoreClaudeCode(s.ClaudeCLI, s.Now())
	switch {
	case err != nil:
		tone = ToneWarning
		message += "\nClaude Code CLI 没能恢复：" + reason(err) + "。"
	case cli:
		message += "\n" + MessageClaudeCodeRestored
	}
	return response(tone, message)
}
