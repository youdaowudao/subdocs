package connect

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"
)

// Result tones: green, amber and red in the window.
const (
	ToneSuccess = "success"
	ToneWarning = "warning"
	ToneError   = "error"
)

// Messages shown in the result bar.
const (
	MessageEmptyKey          = "还没有输入密钥。到 UseGoodAI 网站的「API 密钥」页选一个密钥，点「一键导入」；或复制密钥粘贴到上面，再点「一键连接」。"
	MessageEmptyKeyConnected = "当前已连接。要换密钥：到 UseGoodAI 网站的「API 密钥」页选一个密钥，点「一键导入」；或复制密钥粘贴到上面，再点「一键连接」。"
	MessageBadFormat         = "请粘贴完整密钥，至少 16 位，只含英文字母、数字、- 和 _。"
	MessageRejected          = "服务器拒绝了这把密钥，暂时无法使用。"
	MessageDisabled          = "密钥已停用。"
	MessageTimeout           = "网络超时，未查到余额。"
	MessageOffline           = "网络异常，未查到余额。"
	MessageServerError       = "服务器异常（%s），未查到余额。"
	MessageLinkIncomplete    = "导入链接不完整，请回网站重新点「一键导入」。"
	MessageLinkUnsupported   = "当前助手不支持这个导入，请下载新版助手。"
	MessageNoBalance         = "余额不足。"
	MessageCloseFailed       = "配置已写好，但没能自动关闭 Codex，请手动退出后重新打开。"
	MessageNotClosed         = "没能自动关闭 Codex，请手动退出后重新打开。"
	MessageClosed            = "Codex 已关闭，重新打开即可。"
	MessageRestored          = "已恢复官方登录，重新打开 Codex 后用官方账号登录。"
	MessageRestoredOpen      = "已恢复官方登录，但没能自动关闭 Codex，请手动退出后重新打开，用官方账号登录。"
)

// ActionOpenSite asks the window to offer an "打开网站" button with the result.
const ActionOpenSite = "open-site"

// Result is what one action shows: the bar and the refreshed Codex card.
type Result struct {
	desktopDone bool         // only a completed desktop write may be skipped on a CLI retry
	Imported    bool         `json:"imported,omitempty"`
	Tone        string       `json:"tone"`
	Message     string       `json:"message"`
	Status      Status       `json:"status"`
	Image       ImageStatus  `json:"image"`
	Models      ModelsStatus `json:"models"`
	Claude      ClaudeStatus `json:"claude"`
	Action      string       `json:"action,omitempty"`
}

// Service runs one action at a time; a link that arrives during a
// connection waits for it.
type Service struct {
	CodexHome   string
	BaseURL     string
	Client      *http.Client
	Now         func() time.Time
	StopClients func() StopResult
	// NamesFile remembers the names of imported keys (see names.go). Empty
	// means names are not kept.
	NamesFile string
	// ImageHome is where the image tool lives (see ImageCodexHome); Image
	// installs it. A nil Image means the assistant carries no image tool.
	ImageHome string
	Image     ImageInstaller
	// ModelsHome is where the domestic model script works (CODEX_HOME or
	// ~/.codex, as the script decides); Models runs it.
	ModelsHome string
	Models     ModelsImporter
	// Chinese runs the unchanged language script in its own visible console.
	Chinese ChineseRunner
	// Claude is Claude Desktop, ClaudeCLI the Claude Code CLI; StopClaude
	// closes Claude Desktop (nil: never closed).
	Claude     ClaudeDesktop
	ClaudeCLI  ClaudeCode
	StopClaude func() ClaudeStopResult

	mu sync.Mutex
	// Only positive evidence from an import in this window. Do not persist
	// credentials or probe remote services when rendering the picker.
	rejected sync.Map // key digest -> true
}

// Status reads the current Codex configuration.
func (s *Service) Status() Status {
	status, key := readStatus(s.CodexHome)
	if key != "" {
		status.Name = lookupName(s.NamesFile, key)
	}
	status.AppInstalled = CodexAppDetected(s.Claude.LocalAppData, s.CodexHome)
	return status
}

// Connect writes a complete key locally, then reports any known usage limit.
func (s *Service) Connect(ctx context.Context, raw, name string) Result {
	s.mu.Lock()
	defer s.mu.Unlock()

	key, ok := NormalizeKey(raw)
	if !ok {
		if key == "" {
			result := s.result(ToneError, MessageEmptyKey)
			if result.Status.State == StateUseGoodAI {
				result.Message = MessageEmptyKeyConnected
			}
			result.Action = ActionOpenSite
			return result
		}
		return s.result(ToneError, MessageBadFormat)
	}
	if s.CodexHome == "" {
		return s.result(ToneError, writeFailed(errors.New("找不到当前用户的文件夹")))
	}
	// Codex is closed first, so it reads the new files when it opens again.
	stopped := s.StopClients()
	if err := WriteCodexFiles(s.CodexHome, key, s.Now()); err != nil {
		return s.result(ToneError, writeFailed(err))
	}
	if name != "" {
		// Only shown on the card, so a failure here does not fail the import.
		_ = rememberName(s.NamesFile, key, name)
	}

	check := s.keyInfo(ctx, key)
	message := check.notice()
	tone := ToneSuccess
	if message != "" {
		tone = ToneWarning
	} else if check.HasRemaining {
		message = "余额 " + FormatUSD(check.Remaining) + "。"
	}
	if stopped.Left {
		tone = ToneWarning
		message += MessageNotClosed
	} else if stopped.Closed() {
		message += MessageClosed
	}
	return s.imported(tone, message)
}

func (s *Service) imported(tone, message string) Result {
	r := s.result(tone, message)
	r.Imported = true
	return r
}

// LinkResult is a parsed link, or the message to show when it is rejected.
type LinkResult struct {
	OK          bool   `json:"ok"`
	App         string `json:"app"`
	Key         string `json:"key"`
	Name        string `json:"name"`
	NeedsTarget bool   `json:"needsTarget"`
	Result      Result `json:"result"`
}

// ParseLink checks an import link before the window starts the connection.
func (s *Service) ParseLink(raw string) LinkResult {
	link, problem := ParseImportLink(raw)
	switch problem {
	case LinkOK:
		return LinkResult{OK: true, App: link.App, Key: link.Key, Name: link.Name, NeedsTarget: link.NeedsTarget}
	case LinkUnsupported:
		return LinkResult{Result: s.result(ToneError, MessageLinkUnsupported)}
	default:
		return LinkResult{Result: s.result(ToneError, MessageLinkIncomplete)}
	}
}

// Restore switches Codex back to the official login and closes it.
func (s *Service) Restore() Result {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.CodexHome != "" {
		if err := RestoreOfficial(s.CodexHome, s.Now()); err != nil {
			return s.result(ToneError, "恢复官方登录失败："+reason(err)+"。原配置没有改动，可以重试。")
		}
	}
	if s.StopClients().Left {
		return s.result(ToneWarning, MessageRestoredOpen)
	}
	return s.result(ToneSuccess, MessageRestored)
}

func (s *Service) result(tone, message string) Result {
	return s.resultWithClaude(tone, message, s.ClaudeStatus())
}

func (s *Service) resultWithClaude(tone, message string, claude ClaudeStatus) Result {
	return Result{Tone: tone, Message: message, Status: s.Status(), Image: s.ImageStatus(), Models: s.ModelsStatus(), Claude: claude}
}

// serverProblem names what went wrong for MessageServerError.
func serverProblem(code int) string {
	if code == 0 || code == http.StatusOK {
		return "返回内容异常"
	}
	return fmt.Sprintf("HTTP %d", code)
}

// FormatUSD shows dollars with two decimals, as the website does.
func FormatUSD(amount float64) string {
	return fmt.Sprintf("$%.2f", amount)
}

func writeFailed(err error) string {
	return "写入 Codex 配置失败：" + reason(err) + "。原配置没有改动，可以重试。"
}

// reason keeps the system's own wording (localised on Windows) without the
// Go operation prefix or the full path.
func reason(err error) string {
	var pathError *fs.PathError
	var linkError *os.LinkError
	if errors.As(err, &pathError) {
		err = pathError.Err
	} else if errors.As(err, &linkError) {
		err = linkError.Err
	}
	return strings.TrimRight(strings.TrimSpace(err.Error()), "。.")
}
