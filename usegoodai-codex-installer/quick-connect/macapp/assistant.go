package main

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"usegoodai-quick-connect/connect"
)

// App queues cold-start links until the window has registered its listener.
// No key or URL is stored on disk and no terminal receives the link.
type App struct {
	service *connect.Service
	mu      sync.Mutex
	ready   bool
	links   []string
	emit    func(string)
}

func (a *App) receive(raw string) {
	a.mu.Lock()
	if !a.ready {
		a.links = append(a.links, raw)
		a.mu.Unlock()
		return
	}
	a.mu.Unlock()
	a.emit(raw)
}

func (a *App) TakeLaunchLinks() []string {
	a.mu.Lock()
	defer a.mu.Unlock()
	a.ready = true
	links := a.links
	a.links = nil
	return links
}

func (a *App) ParseLink(raw string) connect.LinkResult {
	return a.service.ParseLink(raw)
}

// Finder provides a minimal environment. Set the default tool directories
// explicitly without running shell login files or reading custom homes.
func appPath(home string) string {
	return strings.Join([]string{"/usr/bin", "/bin", "/usr/sbin", "/sbin", "/opt/homebrew/bin", "/usr/local/bin", filepath.Join(home, ".local/bin"), filepath.Join(home, ".npm-global/bin")}, ":")
}

func script(ctx context.Context, home, file string, args ...string) *exec.Cmd {
	cmd := exec.CommandContext(ctx, "/bin/bash", append([]string{file}, args...)...)
	cmd.Dir = home
	cmd.Env = []string{"HOME=" + home, "LANG=en_US.UTF-8", "LC_ALL=en_US.UTF-8", "PATH=" + appPath(home), "CODEX_HOME=" + filepath.Join(home, ".codex")}
	if temp := os.Getenv("TMPDIR"); temp != "" {
		cmd.Env = append(cmd.Env, "TMPDIR="+temp)
	}
	return cmd
}

type catalog struct{ path string }

func exists(p string) bool {
	st, err := os.Stat(p)
	return err == nil && st.Mode().IsRegular()
}
func (c catalog) Available() bool { return exists(c.path) }

func (c catalog) Run(ctx context.Context, codexHome string, uninstall bool) ([]string, error) {
	ctx, cancel := context.WithTimeout(ctx, 3*time.Minute)
	defer cancel()
	args := []string{"--codex-home", codexHome}
	if uninstall {
		args = append(args, "--uninstall")
	}
	// A nil Stdin is /dev/null. The bundled importer is non-interactive.
	_, err := script(ctx, filepath.Dir(codexHome), c.path, args...).CombinedOutput()
	if ctx.Err() != nil {
		return nil, errors.New("国产模型导入超时")
	}
	if err != nil {
		return nil, errors.New("请关闭 Codex 并检查默认配置目录是否可写")
	}
	return nil, nil
}

type gateway struct {
	home, path string
	service    *connect.Service
	closeApp   func()
}

// The old App and terminal installers could be used independently. A
// credential they left behind is usable input for a native migration, but
// cannot prove the new configuration exists or has taken effect.
func (g gateway) LocalKey() string {
	if key := g.nativeKey(); key != "" {
		return key
	}
	dir := filepath.Join(g.home, "Library/Application Support/UseGoodAI/Antigravity")
	old := connect.Antigravity{Dir: dir, BaseURL: g.service.BaseURL}
	if info, err := os.Lstat(filepath.Join(dir, "connection.json")); err == nil && info.Mode().IsRegular() {
		if key := old.LocalKey(); key != "" {
			return key
		}
	}
	if key := g.legacyCLIKey(filepath.Join(dir, "cli.env"), false); key != "" {
		return key
	}
	return g.legacyCLIKey(filepath.Join(g.home, ".config/fish/conf.d/usegoodai-antigravity-cli.fish"), true)
}

// Read only the old installer's literal fields. Never source a login file.
// The script independently validates the entire file before removing it.
func (g gateway) legacyCLIKey(path string, fish bool) string {
	info, err := os.Lstat(path)
	if err != nil || !info.Mode().IsRegular() {
		return ""
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	lines := strings.Split(strings.TrimSuffix(string(raw), "\n"), "\n")
	if len(lines) < 5 || lines[0] != "# UseGoodAI Antigravity CLI" {
		return ""
	}
	prefix, sep := "export AGY_LLM_GATEWAY_", "="
	if fish {
		prefix, sep = "set -gx AGY_LLM_GATEWAY_", " "
	}
	if lines[1] != prefix+"URL"+sep+g.service.BaseURL ||
		lines[3] != prefix+"WIRE_PROTOCOL"+sep+"genai" ||
		!strings.HasPrefix(lines[4], prefix+"MODELS"+sep+"gemini-") {
		return ""
	}
	rawKey, found := strings.CutPrefix(lines[2], prefix+"API_KEY"+sep)
	if key, valid := connect.NormalizeKey(rawKey); found && valid && key == rawKey {
		return key
	}
	return ""
}

func (g gateway) nativeKey() string {
	raw, err := os.ReadFile(filepath.Join(g.home, ".gemini/config/config.json"))
	if err != nil {
		return ""
	}
	var cfg struct {
		Gateway struct {
			Enabled      bool   `json:"enabled"`
			URL          string `json:"url"`
			APIKey       string `json:"apiKey"`
			WireProtocol string `json:"wireProtocol"`
		} `json:"gateway"`
	}
	if json.Unmarshal(raw, &cfg) != nil {
		return ""
	}
	v := cfg.Gateway
	if !v.Enabled || strings.TrimRight(v.URL, "/") != g.service.BaseURL || v.WireProtocol != "genai" {
		return ""
	}
	key, ok := connect.NormalizeKey(v.APIKey)
	if !ok {
		return ""
	}
	return key
}

func (g gateway) Status() connect.AntigravityStatus {
	var s connect.AntigravityStatus
	for _, root := range []string{"/Applications", filepath.Join(g.home, "Applications")} {
		for _, name := range []string{"Antigravity", "antigravity"} {
			if exists(filepath.Join(root, "Antigravity.app/Contents/MacOS", name)) {
				s.AppDetected = true
			}
		}
	}
	for _, dir := range filepath.SplitList(appPath(g.home)) {
		if exists(filepath.Join(dir, "agy")) {
			s.CLIDetected = true
			break
		}
	}
	if g.nativeKey() != "" {
		ctx, cancel := context.WithTimeout(context.Background(), 4*time.Second)
		defer cancel()
		// The bundled command also checks admin settings and environment
		// priority. A readable file alone cannot establish an active gateway.
		out, err := script(ctx, g.home, g.path, "status").Output()
		if err == nil && strings.Contains(string(out), "已保存 UseGoodAI") {
			s.State = connect.StateUseGoodAI
		}
	}
	return s
}

func (g gateway) Connect(ctx context.Context, raw, name, appPath string) connect.AntigravityResult {
	key, ok := connect.NormalizeKey(raw)
	if !ok {
		return connect.AntigravityResult{Tone: connect.ToneError, Message: connect.MessageBadFormat}
	}
	if g.closeApp != nil {
		g.closeApp()
	}
	ctx, cancel := context.WithTimeout(ctx, 60*time.Second)
	defer cancel()
	cmd := script(ctx, g.home, g.path, "connect", "--from-assistant")
	cmd.Stdin = strings.NewReader(key + "\n")
	output, err := cmd.CombinedOutput()
	if err != nil {
		info := "Antigravity 配置未完成。"
		if ctx.Err() != nil {
			info = "Antigravity 配置超时，请重试。"
		} else {
			// Only display the script's own short Chinese diagnostic.
			for _, line := range strings.Split(string(output), "\n") {
				if strings.ContainsAny(line, "请配置权限运行检查管理员") && !strings.Contains(line, key) && len([]rune(line)) <= 140 {
					info = line
					break
				}
			}
		}
		return connect.AntigravityResult{Tone: connect.ToneError, Message: info}
	}
	if g.nativeKey() != key || g.Status().State != connect.StateUseGoodAI {
		return connect.AntigravityResult{Tone: connect.ToneError, Message: "未能确认 Antigravity 已使用新配置，请重试。"}
	}
	msg := "请重新打开 Antigravity 或终端。"
	tone := connect.ToneSuccess
	check := connect.KeyCheck{State: connect.KeyUsable}
	for _, line := range strings.Split(string(output), "\n") {
		if code, ok := strings.CutPrefix(line, "GATEWAY_STATUS="); ok {
			check.Code = code
		}
		if warning, ok := strings.CutPrefix(line, "提示："); ok && !strings.Contains(warning, key) {
			tone = connect.ToneWarning
			check.State = connect.KeyServerError
			msg = warning + msg
			break
		}
	}
	return connect.AntigravityResult{Imported: true, Tone: tone, Message: msg, Check: check}
}
