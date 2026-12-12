package connect

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"sync"
)

const ToolModels = "models"

// A row never contains the stored credential. The window gets the result of
// reading local files, never a key to send back for an automatic import.
type QuickRow struct {
	App       string `json:"app"`
	Available bool   `json:"available"`
	Ready     bool   `json:"ready"`
	Selected  bool   `json:"selected"`
	Imported  bool   `json:"imported,omitempty"`
	Waiting   bool   `json:"waiting,omitempty"`
	Message   string `json:"message,omitempty"`
	EditKey   bool   `json:"editKey,omitempty"`
	CanUpdate bool   `json:"canUpdate,omitempty"`
}

type QuickView struct {
	Rows    []QuickRow `json:"rows"`
	Website string     `json:"website,omitempty"`
	Note    string     `json:"note,omitempty"`
}

type Credential struct {
	App         string `json:"app"`
	Key         string `json:"key,omitempty"`
	Name        string `json:"name,omitempty"`
	Notice      string `json:"notice,omitempty"`
	Error       string `json:"error,omitempty"`
	automatic   bool
	desktopDone bool
}

// Mac uses its native configuration file. Windows uses current-user variables.
type Gateway interface {
	Status() AntigravityStatus
	LocalKey() string
	Connect(context.Context, string, string, string) AntigravityResult
}

// The model lookup already returned a credential status. Feed it back to
// this window's local choices without a second query.
func (s *Service) ConnectGateway(ctx context.Context, gateway Gateway, raw, name string) AntigravityResult {
	r := gateway.Connect(ctx, raw, name, "")
	if key, ok := NormalizeKey(raw); ok && r.Imported {
		s.noteKeyStatus(key, r.Check)
	}
	return r
}

type QuickOptions struct {
	Service *Service
	Gateway Gateway
	Mac     bool
	Context func() context.Context
	Open    func(string)
	Copy    func(string) bool
	Notify  func(QuickView)
}

// QuickConnect is shared by both windows. Serializing the batch also makes
// an arriving link wait for an in-flight local write. Cancel drops retry
// material and invalidates a late browser delivery.
type QuickConnect struct {
	mu      sync.Mutex
	opts    QuickOptions
	rows    []QuickRow
	retry   map[string]Credential
	site    string
	note    string
	link    string
	handoff *handoff
}

func NewQuickConnect(opts QuickOptions) *QuickConnect {
	if opts.Context == nil {
		opts.Context = context.Background
	}
	return &QuickConnect{opts: opts, retry: make(map[string]Credential)}
}

func codeInstalled(s *Service, mac bool) bool {
	if CodexAppDetected(s.Claude.LocalAppData, s.CodexHome) {
		return true
	}
	if mac {
		home, _ := os.UserHomeDir()
		for _, dir := range []string{"/Applications", filepath.Join(home, "Applications")} {
			for _, app := range []string{"ChatGPT.app", "Codex.app"} {
				if isDir(filepath.Join(dir, app)) {
					return true
				}
			}
		}
		return fileExists("/opt/homebrew/bin/codex") || fileExists("/usr/local/bin/codex") || fileExists(filepath.Join(home, ".local", "bin", "codex"))
	}
	for _, family := range []string{"OpenAI.ChatGPT-Desktop_2p2nqsd0c76g0", "OpenAI.Codex_2p2nqsd0c76g0"} {
		if yes, _ := registeredClaudePackage(family); yes {
			return true
		}
	}
	return fileExists(filepath.Join(s.ClaudeCLI.AppData, "npm", "codex.cmd")) || fileExists(filepath.Join(s.ClaudeCLI.Home, ".local", "bin", "codex.exe"))
}

func fullKey(key string) string {
	if value, ok := NormalizeKey(key); ok {
		return value
	}
	return ""
}

// The same reads drive both the default selections and the subsequent
// reuse decision. Re-read on click because the user can change files.
func (b *QuickConnect) inspect(accept func(string) string) ([]QuickRow, map[string]string) {
	s := b.opts.Service
	var rows []QuickRow
	keys := map[string]string{}
	add := func(app string, available, ready bool, key string) *QuickRow {
		ready = available && ready
		rows = append(rows, QuickRow{App: app, Available: available, Ready: ready, Selected: available && !ready})
		if key != "" {
			keys[app] = key
		}
		return &rows[len(rows)-1]
	}
	installed := codeInstalled(s, b.opts.Mac)
	codex, key := readStatus(s.CodexHome)
	key = accept(key)
	add(LinkAppCodex, installed, codex.State == StateUseGoodAI && key != "", key)
	version := ""
	if s.Image != nil {
		version = s.Image.Version()
	}
	image, ik := ReadImageStatus(s.ImageHome, version)
	ik = accept(ik)
	if image.Shared {
		ik = ""
	}
	imageRow := add(LinkAppImage, (installed || image.State != ImageNone) && version != "", ik != "" && image.State != ImageRepair, ik)
	// The old stand-alone Mac image app could update without a key.
	// Keep updates separate from a key change, even with an old install.
	imageRow.CanUpdate = b.opts.Mac && image.UpdateAvailable && image.State != ImageRepair
	if !b.opts.Mac {
		desktop, dk := readClaudeStatus(s.Claude)
		dk = accept(dk)
		hasDesktop := desktop.State != ClaudeNotInstalled
		hasCLI := s.ClaudeCLI.Installed()
		ck, cliReady := "", false
		if hasCLI {
			ck, cliReady = s.ClaudeCLI.localConfig()
			ck = accept(ck)
		}
		// When both local clients already target us, use the other key if
		// the preferred one is explicitly disabled. No remote call at startup.
		if dk != "" && ck != "" && dk != ck {
			keys["claude-cli"] = ck
		}
		key := dk
		if key == "" {
			key = ck
		}
		ready := (!hasDesktop || desktop.State == ClaudeUseGoodAI && dk != "") && (!hasCLI || (cliReady && ck != "")) && (dk == "" || ck == "" || ck == dk)
		add(LinkAppClaude, hasDesktop || hasCLI, ready, key)
	}
	g := b.opts.Gateway
	status := g.Status()
	key = accept(g.LocalKey())
	add(LinkAppAntigravity, status.AppDetected || status.CLIDetected, status.State == StateUseGoodAI && key != "", key)
	if b.opts.Mac {
		add(ToolModels, installed && s.Models != nil && s.Models.Available(), s.ModelsStatus().State == ModelsActive && fileExists(filepath.Join(s.ModelsHome, modelsCatalogName)), "")
	}
	return rows, keys
}

func (b *QuickConnect) view() QuickView {
	return QuickView{Rows: append([]QuickRow(nil), b.rows...), Website: b.site, Note: b.note}
}
func (b *QuickConnect) reset() {
	b.endWebsite()
	b.rows = nil
	b.retry = make(map[string]Credential)
}
func (b *QuickConnect) Cancel() {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.reset()
}

func (b *QuickConnect) Choices() QuickView {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.reset()
	b.rows, _ = b.inspect(b.opts.Service.reusable)
	return b.view()
}

func (b *QuickConnect) apply(row *QuickRow, value Credential) {
	s := b.opts.Service
	ctx := b.opts.Context()
	app := row.App
	row.Message = ""
	row.EditKey = false
	row.Waiting = false
	row.Imported = false
	delete(b.retry, app)
	if value.Error != "" {
		row.Message = value.Error
		return
	}
	if app != ToolModels {
		if k, ok := NormalizeKey(value.Key); !ok {
			row.Message = MessageBadFormat
			row.EditKey = true
			// Remember only that an explicit correction is needed. An empty
			// retry should not silently replace it with the old local key.
			b.retry[app] = Credential{App: app}
			return
		} else {
			value.Key = k
		}
	}
	var r Result
	switch app {
	case LinkAppCodex:
		r = s.Connect(ctx, value.Key, value.Name)
	case LinkAppImage:
		r = s.InstallImage(ctx, value.Key, value.Name)
	case LinkAppClaude:
		r = s.connectClaude(ctx, value.Key, value.Name, value.desktopDone, value.automatic)
		if r.Action == ActionOpenSite {
			row.Waiting = true
			row.Message = r.Message
			return
		}
		value.desktopDone = r.desktopDone
	case LinkAppAntigravity:
		ag := s.ConnectGateway(ctx, b.opts.Gateway, value.Key, value.Name)
		r.Imported, r.Message = ag.Imported, strings.TrimPrefix(ag.Message, "已保存 UseGoodAI 接入配置。")
	case ToolModels:
		r = s.ImportModels(ctx, false)
		if r.Tone != ToneError {
			r.Imported = r.Models.State == ModelsActive && fileExists(filepath.Join(s.ModelsHome, modelsCatalogName))
			if r.Imported {
				r.Message = "请重新打开 Codex。"
			} else {
				r.Message = "没有读到已导入的国产模型。"
			}
		}
	default:
		return
	}
	row.Imported = r.Imported
	row.Message = r.Message
	if row.Imported {
		row.Ready = true
		row.Selected = false
		if msg := refusalNotice(value.Notice); msg != "" {
			if !strings.Contains(row.Message, msg) {
				row.Message = msg + row.Message
			}
		}
	} else {
		row.Selected = true
		if app != ToolModels {
			b.retry[app] = value
		}
	}
}

func (b *QuickConnect) waiting() []string {
	var missing []string
	for _, row := range b.rows {
		if row.Waiting && row.App != ToolModels {
			missing = append(missing, row.App)
		}
	}
	return missing
}

// The catalog is a Codex root setting. A late Codex import resets it, so
// defer a requested catalog until this batch's Codex decision is known.
func (b *QuickConnect) finishModels() {
	for i := range b.rows {
		r := &b.rows[i]
		// Both rows write the same config.toml. If Codex needs a retry
		// keep the catalog selected until its root config is final.
		if r.App == LinkAppCodex && r.Selected {
			return
		}
		if r.App == ToolModels {
			if r.Waiting {
				b.apply(r, Credential{})
			} else if r.Ready && (b.opts.Service.ModelsStatus().State != ModelsActive || !fileExists(filepath.Join(b.opts.Service.ModelsHome, modelsCatalogName))) {
				// A late or retried Codex write can detach this catalog.
				// Never display an old success or reapply an unselected row.
				r.Ready, r.Imported, r.Message = false, false, ""
			}
		}
	}
}

func (b *QuickConnect) Run(selected []string, pasted map[string]string) QuickView {
	return b.run(selected, pasted, "")
}

// ImportOne applies a single targeted website link in the Mac window.
func (b *QuickConnect) ImportOne(app, key, name string) QuickView {
	if app != LinkAppImage && app != LinkAppCodex && app != LinkAppAntigravity {
		return QuickView{}
	}
	return b.run([]string{app}, map[string]string{app: key}, displayName(name))
}

func (b *QuickConnect) run(selected []string, pasted map[string]string, name string) QuickView {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.endWebsite()
	picks := map[string]bool{}
	for _, app := range selected {
		picks[app] = true
	}
	fresh, keys := b.inspect(b.opts.Service.reusable)
	previous := b.rows
	b.rows = fresh
	for i := range b.rows {
		r := &b.rows[i]
		if !picks[r.App] {
			r.Selected = false
			delete(b.retry, r.App)
			if i < len(previous) && previous[i].App == r.App && previous[i].Imported && r.Ready {
				*r = previous[i]
			}
			continue
		}
		r.Selected = true
		if r.App == ToolModels {
			r.Waiting = true
			continue
		}
		credential, retry := b.retry[r.App]
		if raw, provided := pasted[r.App]; provided {
			credential = Credential{App: r.App, Key: raw, Name: name}
		} else if !retry {
			if keys[r.App] == "" {
				r.Waiting = true
				continue
			}
			credential = Credential{App: r.App, Key: keys[r.App], automatic: true}
		}
		b.apply(r, credential)
		if r.App == LinkAppClaude && r.Waiting && credential.automatic {
			// Try the other installed client only when no write has taken place.
			if alternate := keys["claude-cli"]; alternate != "" && alternate != credential.Key {
				b.apply(r, Credential{App: r.App, Key: alternate, automatic: true})
			}
		}
	}
	b.finishModels()
	return b.view()
}

// A website link is an explicit request for its own target. Keep all other
// results and pending selections when that target was not in the first batch.
func (b *QuickConnect) Supply(app, key, name string) QuickView {
	b.mu.Lock()
	defer b.mu.Unlock()
	for i := range b.rows {
		r := &b.rows[i]
		if r.App != app || app == ToolModels {
			continue
		}
		if r.Imported {
			// An explicit import can have a known limitation. Verify what
			// actually landed on disk, independent of future automatic reuse.
			fresh, keys := b.inspect(fullKey)
			if fresh[i].Ready && keys[app] != "" && keys[app] == strings.TrimSpace(key) {
				return b.view()
			}
		}
		b.apply(r, Credential{App: app, Key: key, Name: displayName(name)})
		b.finishModels()
		if len(b.waiting()) == 0 {
			b.endWebsite()
		}
		return b.view()
	}
	return QuickView{}
}

func (b *QuickConnect) CancelWebsite() {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.endWebsite()
	for i := range b.rows {
		b.rows[i].Waiting = false
	}
}

func (b *QuickConnect) CopyLink() bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.link != "" && b.opts.Copy != nil && b.opts.Copy(b.link)
}

// UpdateImage only acts on the existing update button. Keep unsent keys
// and the current selection in the web view, even if an update fails.
func (b *QuickConnect) UpdateImage() (string, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	for i := range b.rows {
		row := &b.rows[i]
		if row.App != LinkAppImage || !row.CanUpdate {
			continue
		}
		r := b.opts.Service.UpdateImage(b.opts.Context())
		if r.Tone == ToneError {
			return "", errors.New(r.Message)
		}
		if r.Image.Version == "" || r.Image.UpdateAvailable || (r.Image.State != ImageReady && r.Image.State != ImageNoKey) {
			return "", errors.New("未读到更新后的生图工具，请重试。")
		}
		row.CanUpdate = false
		return r.Image.Version, nil
	}
	return "", errors.New("没有可更新的生图工具。")
}

func (b *QuickConnect) Download(app string) {
	var addr string
	switch app {
	case LinkAppCodex, LinkAppImage, ToolModels:
		addr = ChatGPTDownloadURL
	case LinkAppClaude:
		addr = ClaudeDownloadURL
	case LinkAppAntigravity:
		addr = AntigravityDownloadURL
	}
	if addr != "" && b.opts.Open != nil {
		b.opts.Open(addr)
	}
}
