package connect

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"reflect"
	"runtime"
	"strings"
	"sync/atomic"
	"testing"
)

type fakeGatewayApp struct {
	key      string
	attempts int
	fail     bool
}

func (f *fakeGatewayApp) Status() AntigravityStatus {
	state := StateNone
	if f.key != "" {
		state = StateUseGoodAI
	}
	return AntigravityStatus{State: state, CLIDetected: true}
}
func (f *fakeGatewayApp) LocalKey() string { return f.key }
func (f *fakeGatewayApp) Connect(_ context.Context, k, _, _ string) AntigravityResult {
	f.attempts++
	if f.fail {
		return AntigravityResult{Tone: ToneError, Message: "文件不可写"}
	}
	f.key = k
	return AntigravityResult{Tone: ToneSuccess, Imported: true}
}
func fixtureBatch(t *testing.T) (*QuickConnect, *Service, *fakeGatewayApp, *int) {
	t.Helper()
	s, stops := newTestService(t, 200, `{"isValid":true,"remaining":0}`, StopResult{Codex: true})
	if err := os.MkdirAll(s.CodexHome, 0700); err != nil {
		t.Fatal(err)
	}
	s.ImageHome = s.CodexHome
	s.Image = &fakeImageTool{version: "1.0.0"}
	s.Claude = claudeAt(t.TempDir())
	s.ClaudeCLI = ClaudeCode{Home: t.TempDir(), AppData: t.TempDir()}
	g := &fakeGatewayApp{}
	b := NewQuickConnect(QuickOptions{Service: s, Gateway: g})
	t.Cleanup(b.Cancel)
	return b, s, g, stops
}
func TestBatchDefaultsAndNoImplicitWrites(t *testing.T) {
	b, s, g, stops := fixtureBatch(t)
	var calls atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		calls.Add(1)
		if r.URL.Path != "/v1/usage" {
			t.Error("unexpected lookup")
		}
		w.WriteHeader(403)
		_, _ = w.Write([]byte(`{"code":"ACCESS_DENIED"}`))
	}))
	defer server.Close()
	s.BaseURL = server.URL
	g.key = fixtureKey
	for _, state := range []string{"fresh", "other", "official", "invalid", "masked", "connected", "shared"} {
		t.Run(state, func(t *testing.T) {
			root := s.CodexHome
			switch state {
			case "other", "official", "invalid":
				config := map[string]string{"other": strings.ReplaceAll(ConfigContent(), BaseURL, "https://example.invalid"), "official": "", "invalid": "[bad"}[state]
				writeFile(t, filepath.Join(root, "config.toml"), config)
				writeFile(t, filepath.Join(root, "auth.json"), AuthContent(fixtureKey))
			case "masked", "connected", "shared":
				k := fixtureKey
				if state == "masked" {
					k = MaskKey(k)
				}
				writeFile(t, filepath.Join(root, "config.toml"), ConfigContent())
				writeFile(t, filepath.Join(root, "auth.json"), AuthContent(k))
				if state == "shared" {
					dir := filepath.Join(root, "tools", imageToolDirectory)
					writeFile(t, filepath.Join(dir, imageManifestName), `{"managed_by":"usegoodai-imagines-tool","version":"0.9.9","files":{}}`)
					writeFile(t, imageProgram(dir), "fixture")
					writeFile(t, filepath.Join(dir, imageKeySourceName), imageKeyFromAuth)
				}
			}
			before := snapshot(t, root)
			v := b.Choices()
			if len(v.Rows) != 4 || v.Rows[0].Selected != (state != "connected" && state != "shared") || !v.Rows[1].Selected || v.Rows[2].Available || v.Rows[3].Selected {
				t.Fatal(v)
			}
			_, keys := b.inspect(s.reusable)
			if (keys["codex"] != "") != v.Rows[0].Ready || keys["image"] != "" {
				t.Fatal("wrong local credential source")
			}
			if !reflect.DeepEqual(before, snapshot(t, root)) || *stops != 0 || calls.Load() != 0 {
				t.Fatal("startup side effects")
			}
			raw, _ := json.Marshal(v)
			if bytes.Contains(raw, []byte(fixtureKey)) {
				t.Fatal("local key sent to the view")
			}
		})
	}
	v := b.Run([]string{"image"}, nil)
	if !v.Rows[1].Waiting || calls.Load() != 0 {
		t.Fatal("shared key masqueraded as image key")
	}
	if x := b.Supply("unknown", fixtureKey+"z", ""); x.Rows != nil {
		t.Fatal("unknown link changed the batch")
	}
	v = b.Supply("image", "custom-fixture-1234", "画图")
	if !v.Rows[1].Imported || !strings.Contains(v.Rows[1].Message, "IP") || calls.Load() != 1 || *stops != 0 {
		t.Fatal(v)
	}
	if _, actual := readStatus(s.CodexHome); actual != fixtureKey {
		t.Fatal("image changed programming key")
	}
	for _, item := range b.Choices().Rows {
		if item.Selected {
			t.Fatal("all connected", item)
		}
	}
}

func TestBatchPartialRetryAndSelection(t *testing.T) {
	b, s, g, stops := fixtureBatch(t)
	g.fail = true
	b.Choices()
	v := b.Run([]string{"codex", "antigravity", "antigravity", "image"}, map[string]string{"codex": fixtureKey, "antigravity": fixtureKey + "a", "image": "***", "claude": fixtureKey})
	if !v.Rows[0].Imported || v.Rows[0].Selected || !strings.Contains(v.Rows[0].Message, "余额不足") || v.Rows[1].Message != MessageBadFormat || v.Rows[2].Imported || v.Rows[3].Imported || g.attempts != 1 || *stops != 1 {
		t.Fatal(v)
	}
	g.fail = false
	v = b.Run([]string{"antigravity", "image"}, map[string]string{"image": fixtureKey + "z"})
	if *stops != 1 || g.attempts != 2 || g.key != fixtureKey+"a" || !v.Rows[0].Imported || !v.Rows[1].Imported || !v.Rows[3].Imported || len(b.retry) > 0 {
		t.Fatal(v)
	}
	v = b.Run([]string{"codex"}, map[string]string{"codex": fixtureKey + "x"})
	if _, got := readStatus(s.CodexHome); !v.Rows[0].Imported || got != fixtureKey+"x" || *stops != 2 {
		t.Fatal("explicit key did not win")
	}
}

func TestBatchOnlyOneMissingWebsite(t *testing.T) {
	b, s, _, stops := fixtureBatch(t)
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/auto-connect.json" {
			if r.Header.Get("Authorization") != "" {
				t.Error("auth sent to marker")
			}
			w.Header().Set("Content-Type", "application/json")
			_, _ = w.Write([]byte(`{"version":1}`))
			return
		}
		w.WriteHeader(503)
	}))
	defer server.Close()
	s.BaseURL = server.URL
	opens := 0
	b.opts.Open = func(link string) {
		opens++
		if !strings.HasPrefix(link, "http://127.0.0.1:") || strings.Contains(link, fixtureKey) {
			t.Error("bad launch")
		}
	}
	notify := make(chan QuickView, 1)
	b.opts.Notify = func(v QuickView) { notify <- v }
	if err := WriteCodexFiles(s.CodexHome, fixtureKey, fixedTime); err != nil {
		t.Fatal(err)
	}
	v := b.Run([]string{"codex", "image", "antigravity"}, nil)
	if !v.Rows[0].Imported || !v.Rows[1].Waiting || !v.Rows[3].Waiting || *stops != 1 {
		t.Fatal(v)
	}
	v = b.Website()
	b.Website()
	h := b.handoff
	if opens != 1 || v.Website != "auto" || !reflect.DeepEqual(h.request.Apps, []string{"image", "antigravity"}) {
		t.Fatal(v)
	}
	// A single-item legacy link arrives while the rest of the site is pending.
	b.Supply("image", fixtureKey+"site", "legacy")
	b.receive(h, []Credential{{App: "image", Key: fixtureKey + "late"}, {App: "antigravity", Error: "没有分组"}})
	v = <-notify
	_, actual := ReadImageStatus(s.ImageHome, "")
	if actual != fixtureKey+"site" || !v.Rows[1].Imported || v.Rows[3].Message != "没有分组" || *stops != 1 {
		t.Fatal(v)
	}
	b.receive(h, []Credential{{App: "antigravity", Key: fixtureKey}})
	if len(notify) != 0 {
		t.Fatal("late callback accepted")
	}
}

func TestLegacyLinkKeepsOtherPendingRows(t *testing.T) {
	for _, mac := range []bool{false, true} {
		b, s, g, stops := fixtureBatch(t)
		b.opts.Mac = mac
		stub := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.URL.Path == "/auto-connect.json" {
				w.WriteHeader(404)
				return
			}
			w.WriteHeader(503)
		}))
		defer stub.Close()
		s.BaseURL = stub.URL
		b.Run([]string{"codex", "image"}, nil)
		b.Website()
		if v := b.Supply("antigravity", fixtureKey, ""); len(v.Rows) == 0 || !v.Rows[0].Waiting || !v.Rows[1].Waiting || g.attempts != 1 || v.Website != "keys" {
			t.Fatal("independent explicit link discarded pending choices", v)
		}
		for i := 0; i < 2; i++ {
			v := b.Supply("codex", fixtureKey+"a", "")
			if len(v.Rows) == 0 || !v.Rows[0].Imported || !v.Rows[1].Selected || !v.Rows[1].Waiting || v.Website != "keys" || *stops != 1 {
				t.Fatal("duplicate link restarted completed work", v)
			}
		}
		if v := b.Supply("codex", fixtureKey+"b", ""); len(v.Rows) == 0 || *stops != 2 || !v.Rows[1].Waiting {
			t.Fatal("replacement link ignored", v)
		}
		if v := b.Supply("image", fixtureKey+"c", ""); !v.Rows[1].Imported || v.Website != "" || !v.Rows[0].Imported || len(b.waiting()) != 0 {
			t.Fatal(v)
		}
		if _, key := readStatus(s.CodexHome); key != fixtureKey+"b" {
			t.Fatal("Codex credential not replaced")
		}
	}
}

func TestBatchOfflineAndOldSite(t *testing.T) {
	b, s, _, stops := fixtureBatch(t)
	var oldURLs []string
	b.opts.Open = func(url string) { oldURLs = append(oldURLs, url) }
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html")
		_, _ = w.Write([]byte("<html></html>"))
	}))
	s.BaseURL = server.URL
	b.Run([]string{"codex", "image"}, nil)
	v := b.Website()
	if !reflect.DeepEqual(oldURLs, []string{server.URL + "/keys"}) || v.Website != "keys" || !v.Rows[0].Waiting {
		t.Fatal(v)
	}
	server.Close()
	b.Cancel()
	b.Run([]string{"codex", "image"}, map[string]string{"image": fixtureKey})
	v = b.Website()
	if !v.Rows[1].Imported || !v.Rows[0].Selected || v.Rows[0].Imported || v.Rows[0].Message != siteError("OFFLINE") || *stops != 0 {
		t.Fatal(v)
	}
	if v = b.Supply("codex", fixtureKey, "已打开的网页"); !v.Rows[0].Imported || *stops != 1 {
		t.Fatal(v)
	}
}

type catalogProbe struct{ calls int }

func (*catalogProbe) Available() bool { return true }
func (m *catalogProbe) Run(_ context.Context, home string, _ bool) ([]string, error) {
	m.calls++
	if _, err := os.Stat(filepath.Join(home, "auth.json")); err != nil {
		return nil, errors.New("Codex must go first")
	}
	for f, v := range map[string]string{modelsManagedName: `["fixture"]`, modelsCatalogName: `{}`, "config.toml": "model_catalog_json = \"usegoodai-models.json\"\n" + ConfigContent()} {
		if err := os.WriteFile(filepath.Join(home, f), []byte(v), 0600); err != nil {
			return nil, err
		}
	}
	return nil, nil
}
func TestMacOrderAndNoClaude(t *testing.T) {
	b, s, _, stops := fixtureBatch(t)
	models := &catalogProbe{}
	b.opts.Mac = true
	s.ModelsHome = s.CodexHome
	s.Models = models
	for _, item := range b.Choices().Rows {
		if item.App == "claude" {
			t.Fatal("Mac requested Claude")
		}
	}
	b.Run([]string{"models", "codex"}, nil)
	if models.calls != 0 || !reflect.DeepEqual(b.waiting(), []string{"codex"}) {
		t.Fatal("catalog could be lost after a late Codex write")
	}
	v := b.Supply("codex", fixtureKey, "")
	if !v.Rows[3].Imported || models.calls != 1 || *stops != 1 {
		t.Fatal(v)
	}
	v = b.Run([]string{"codex"}, nil)
	if v.Rows[3].Ready || v.Rows[3].Imported {
		t.Error("catalog still reports success after Codex removed the setting")
	}
	if models.calls != 1 || s.ModelsStatus().State == ModelsActive {
		t.Fatal("unselected catalog was re-applied")
	}
}

func TestRepeatedRejectedLinkDoesNotDetachCatalog(t *testing.T) {
	b, s, _, stops := fixtureBatch(t)
	server := fakeGateway(t, http.StatusUnauthorized, `{"code":"API_KEY_DISABLED"}`, 200, imageModels)
	s.BaseURL = server.URL
	b.opts.Mac = true
	models := &catalogProbe{}
	s.Models, s.ModelsHome = models, s.CodexHome
	b.Run([]string{"codex", "models", "image"}, nil)
	for i := 0; i < 2; i++ {
		v := b.Supply("codex", fixtureKey, "")
		if !v.Rows[0].Imported || !strings.Contains(v.Rows[0].Message, MessageDisabled) ||
			!v.Rows[1].Waiting || !v.Rows[3].Imported || *stops != 1 || models.calls != 1 ||
			s.ModelsStatus().State != ModelsActive {
			t.Fatalf("delivery %d: duplicate invalidated prior results: %+v", i+1, v.Rows)
		}
	}
	if s.reusable(fixtureKey) != "" {
		t.Fatal("a duplicate link must not authorize automatic reuse")
	}
	// A real change on disk still requires applying the explicit request.
	writeFile(t, filepath.Join(s.CodexHome, "auth.json"), AuthContent("another_credential"))
	b.Supply("codex", fixtureKey, "")
	if *stops != 2 {
		t.Fatal("same requested key but a different local file was ignored")
	}
}

func TestClaudeModelRefusalSurvivesUnavailableUsage(t *testing.T) {
	for _, code := range []string{"INVALID_API_KEY", "API_KEY_DISABLED", "API_KEY_EXPIRED", "ACCESS_DENIED", "API_KEY_QUOTA_EXHAUSTED", "INSUFFICIENT_BALANCE"} {
		t.Run(code, func(t *testing.T) {
			s, stops := newClaudeService(t, `{"isValid":true}`, claudeModelsAnswer)
			var usage atomic.Int32
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.URL.Path == modelsPath {
					w.WriteHeader(http.StatusForbidden)
					_, _ = w.Write([]byte(`{"error":{"type":"` + code + `","message":"never echo this"}}`))
					return
				}
				usage.Add(1)
				w.WriteHeader(http.StatusServiceUnavailable)
			}))
			defer server.Close()
			s.BaseURL = server.URL
			result := s.ConnectClaude(context.Background(), fixtureKey, "")
			if !result.Imported || *stops != 1 || !strings.Contains(result.Message, refusalNotice(code)) ||
				strings.Contains(result.Message, "never echo this") || usage.Load() != 0 {
				t.Fatalf("model refusal lost, redundant lookups %d: %s", usage.Load(), result.Message)
			}
			rejected := code == "INVALID_API_KEY" || code == "API_KEY_DISABLED" || code == "API_KEY_EXPIRED"
			if (s.reusable(fixtureKey) == "") != rejected {
				t.Fatal("automatic reuse does not match explicit status")
			}
		})
	}
}

func TestRetryInvalidPasteCannotReuseOldKey(t *testing.T) {
	b, s, _, stops := fixtureBatch(t)
	if err := WriteCodexFiles(s.CodexHome, fixtureKey, fixedTime); err != nil {
		t.Fatal(err)
	}
	before := snapshot(t, s.CodexHome)
	for _, pasted := range []map[string]string{{"codex": "****"}, nil, {"codex": ""}} {
		v := b.Run([]string{"codex"}, pasted)
		if v.Rows[0].Imported || !v.Rows[0].Selected || v.Rows[0].Message != MessageBadFormat || *stops != 0 || !reflect.DeepEqual(before, snapshot(t, s.CodexHome)) {
			t.Fatal("bad explicit entry silently used old credential", v)
		}
	}
	if v := b.Run([]string{"codex"}, map[string]string{"codex": fixtureKey + "new"}); !v.Rows[0].Imported || *stops != 1 {
		t.Fatal(v)
	}
}

func TestCLIOverrideReusesCredentialButStillRepairs(t *testing.T) {
	b, s, _, _ := fixtureBatch(t)
	cli := s.ClaudeCLI
	writeFile(t, filepath.Join(cli.Home, ".local/bin/claude.exe"), "test")
	for _, body := range []string{
		`{"env":{"ANTHROPIC_BASE_URL":"https://api.usegoodai.com","ANTHROPIC_AUTH_TOKEN":"synthetic_cli_test","ANTHROPIC_MODEL":"other"}}`,
		`{"model":"fake-provider","env":{"ANTHROPIC_BASE_URL":"https://api.usegoodai.com","ANTHROPIC_AUTH_TOKEN":"synthetic_cli_test"}}`,
	} {
		writeFile(t, cli.settingsPath(), body)
		if c := b.Choices().Rows[2]; !c.Selected || c.Ready {
			t.Fatal(c)
		}
		if c := b.Run([]string{"claude"}, nil).Rows[2]; !c.Imported || c.Waiting || !cli.ConnectedWith("synthetic_cli_test") {
			t.Fatal(c)
		}
		if c := b.Choices().Rows[2]; c.Selected || !c.Ready {
			t.Fatal(c)
		}
	}
}

func TestExplicitInvalidationOnlyAffectsAutomaticReuse(t *testing.T) {
	for _, code := range []string{"INVALID_API_KEY", "API_KEY_DISABLED", "API_KEY_EXPIRED", "API_KEY_QUOTA_EXHAUSTED", "ACCESS_DENIED", "INSUFFICIENT_BALANCE"} {
		t.Run(code, func(t *testing.T) {
			b, s, _, stops := fixtureBatch(t)
			server := fakeGateway(t, 403, `{"code":"`+code+`"}`, 200, imageModels)
			s.BaseURL = server.URL
			a := b.Run([]string{"codex"}, map[string]string{"codex": fixtureKey}).Rows[0]
			if !a.Imported || *stops != 1 {
				t.Fatal("explicit key not written")
			}
			rejected := code == "INVALID_API_KEY" || code == "API_KEY_DISABLED" || code == "API_KEY_EXPIRED"
			if c := b.Choices().Rows[0]; c.Selected != rejected || c.Ready == rejected {
				t.Error(c)
			}
			if c := b.Run([]string{"codex"}, nil).Rows[0]; c.Waiting != rejected || c.Imported == rejected {
				t.Error(c)
			}
			if rejected && *stops != 1 {
				t.Fatal("stopped client while waiting")
			}
		})
	}
}

func TestMissingImageProgramRepair(t *testing.T) {
	b, s, _, _ := fixtureBatch(t)
	tool := s.Image.(*fakeImageTool)
	if err := tool.Install(context.Background(), s.ImageHome, fixtureKey); err != nil {
		t.Fatal(err)
	}
	base := filepath.Join(s.ImageHome, "tools", imageToolDirectory)
	name := imageToolDirectory
	if runtime.GOOS == "windows" {
		name += ".exe"
	}
	program := filepath.Join(base, name)
	writeFile(t, filepath.Join(base, "history"), "preserve")
	_ = os.Remove(program)
	if c := b.Choices().Rows[1]; c.Ready || !c.Selected {
		t.Error("missing executable reported ready")
	}
	v := b.Run([]string{"image"}, nil)
	if !v.Rows[1].Imported || !fileExists(program) || readFile(t, filepath.Join(base, "history")) != "preserve" || tool.updates != 1 {
		t.Fatal("repair incomplete")
	}
}

func TestClaudeMergeRejectsOnlyKnownInvalidLocalCredential(t *testing.T) {
	b, s, _, _ := fixtureBatch(t)
	fallback := fixtureKey + "-cli"
	s.Claude = claudeFixture(t)
	writeFile(t, filepath.Join(s.ClaudeCLI.Home, ".local/bin/claude.exe"), "test")
	if err := WriteClaudeDesktop(s.Claude, fixtureKey, nil, fixedTime); err != nil {
		t.Fatal(err)
	}
	if err := WriteClaudeCode(s.ClaudeCLI, fallback, fixedTime); err != nil {
		t.Fatal(err)
	}
	var usage atomic.Int32
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/v1/models" {
			w.WriteHeader(503)
			return
		}
		usage.Add(1)
		if r.Header.Get("Authorization") == "Bearer "+fixtureKey {
			w.WriteHeader(401)
			_, _ = w.Write([]byte(`{"code":"API_KEY_DISABLED"}`))
			return
		}
		_, _ = w.Write([]byte(`{"isValid":true,"remaining":0}`))
	}))
	defer server.Close()
	s.BaseURL = server.URL
	if row := b.Choices().Rows[2]; !row.Selected || usage.Load() != 0 {
		t.Fatal(row)
	}
	if row := b.Run([]string{"claude"}, nil).Rows[2]; !row.Imported || !strings.Contains(row.Message, "余额不足") {
		t.Fatal(row)
	}
	if _, actual := readClaudeStatus(s.Claude); actual != fallback || !s.ClaudeCLI.ConnectedWith(fallback) || usage.Load() != 2 {
		t.Fatal("disabled desktop key replaced a usable CLI key or duplicate usage query")
	}
}

func TestClaudeLocalRefusalBeforeMerge(t *testing.T) {
	const other = fixtureKey + "-other"
	for _, tc := range []struct {
		name, desktop, cli, code, want string
		explicit                       bool
	}{
		{"keep working CLI", fixtureKey, other, "API_KEY_DISABLED", other, false},
		{"only CLI disabled", "", fixtureKey, "API_KEY_DISABLED", "", false},
		{"both expired", fixtureKey, other, "API_KEY_EXPIRED", "", false},
		{"limited", fixtureKey, other, "ACCESS_DENIED", fixtureKey, false},
		{"explicit", fixtureKey, other, "API_KEY_DISABLED", fixtureKey, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			b, s, _, _ := fixtureBatch(t)
			s.Claude = claudeFixture(t)
			writeFile(t, filepath.Join(s.ClaudeCLI.Home, ".local/bin/claude.exe"), "test")
			if tc.desktop != "" {
				if err := WriteClaudeDesktop(s.Claude, tc.desktop, nil, fixedTime); err != nil {
					t.Fatal(err)
				}
			}
			if err := WriteClaudeCode(s.ClaudeCLI, tc.cli, fixedTime); err != nil {
				t.Fatal(err)
			}
			var stops int
			s.StopClaude = func() ClaudeStopResult { stops++; return ClaudeStopResult{} }
			var usage atomic.Int32
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.URL.Path == "/v1/usage" {
					usage.Add(1)
					w.WriteHeader(503)
					return
				}
				if r.Header.Get("Authorization") == "Bearer "+fixtureKey || tc.code == "API_KEY_EXPIRED" {
					w.WriteHeader(403)
					_, _ = w.Write([]byte(`{"code":"` + tc.code + `"}`))
					return
				}
				_, _ = w.Write([]byte(`{"data":[{"id":"claude-opus-4-6"}]}`))
			}))
			defer server.Close()
			s.BaseURL = server.URL
			if !b.Choices().Rows[2].Selected {
				t.Fatal("not selected")
			}
			var pasted map[string]string
			if tc.explicit {
				pasted = map[string]string{"claude": fixtureKey}
			}
			row := b.Run([]string{"claude"}, pasted).Rows[2]
			_, actual := readClaudeStatus(s.Claude)
			if tc.want == "" {
				if stops != 0 || row.Imported || !row.Waiting || !row.Selected || actual != tc.desktop || !s.ClaudeCLI.ConnectedWith(tc.cli) {
					t.Fatal("known rejected local credential was applied", row, stops)
				}
			} else if !row.Imported || row.Waiting || stops != 1 || actual != tc.want || !s.ClaudeCLI.ConnectedWith(tc.want) {
				t.Fatal("wrong local credential or more than one stop", row, stops)
			}
			if tc.want != other && usage.Load() != 0 {
				t.Fatal("unnecessary usage request after model refusal")
			}
		})
	}
}

func TestQuickRepairConflictingCodexConfig(t *testing.T) {
	for _, setup := range []string{
		"profile = \"custom\"\n",
		"forced_login_method = \"chatgpt\"\n",
		"cli_auth_credentials_store = \"keyring\"\n",
	} {
		b, s, _, stops := fixtureBatch(t)
		if err := WriteCodexFiles(s.CodexHome, fixtureKey, fixedTime); err != nil {
			t.Fatal(err)
		}
		config := setup + ConfigContent()
		if strings.HasPrefix(setup, "profile") {
			config += "\n[profiles.custom]\nmodel_provider=\"old\"\n[model_providers.old]\nbase_url=\"https://relay.invalid\"\n"
		}
		writeFile(t, filepath.Join(s.CodexHome, "config.toml"), config)
		if r := b.Choices().Rows[0]; !r.Selected || r.Ready {
			t.Errorf("override incorrectly counted as ready for %s", setup)
		}
		r := b.Run([]string{"codex"}, nil).Rows[0]
		if !r.Imported || *stops != 1 || r.Waiting {
			t.Fatal("did not repair with the local key", r)
		}
		if status, key := readStatus(s.CodexHome); status.State != StateUseGoodAI || key != fixtureKey {
			t.Fatal("repair not effective")
		}
	}
}
func TestClaudePartialRetrySameKeyAndBrokenDesktop(t *testing.T) {
	b, s, _, _ := fixtureBatch(t)
	s.Claude = claudeFixture(t)
	writeFile(t, filepath.Join(s.ClaudeCLI.Home, ".local/bin/claude.exe"), "test")
	if err := WriteClaudeDesktop(s.Claude, fixtureKey, nil, fixedTime); err != nil {
		t.Fatal(err)
	}
	broken := s.Claude.configPaths()[1]
	writeFile(t, broken, "{broken")
	stops := 0
	s.StopClaude = func() ClaudeStopResult { stops++; return ClaudeStopResult{} }
	for i := 1; i <= 2; i++ {
		r := b.Run([]string{"claude"}, nil).Rows[2]
		if r.Imported || !r.Selected || r.Waiting || !strings.Contains(r.Message, "写入失败") ||
			!s.ClaudeCLI.ConnectedWith(fixtureKey) || stops != i || readFile(t, broken) != "{broken" {
			t.Fatal("broken desktop skipped on attempt", i, r)
		}
	}
	if r := b.Choices().Rows[2]; !r.Selected || r.Ready {
		t.Fatal("incomplete desktop marked as ready")
	}
	writeFile(t, broken, "{}")
	if r := b.Run([]string{"claude"}, nil).Rows[2]; !r.Imported || stops != 3 || ReadClaudeStatus(s.Claude).State != ClaudeUseGoodAI {
		t.Fatal("desktop not repaired", r)
	}
}
func TestAntigravityOfflineAfterExplicitRejection(t *testing.T) {
	a, _, _ := antigravityTestGateway(t)
	s := &Service{}
	first := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(401)
		_, _ = w.Write([]byte(`{"code":"INVALID_API_KEY"}`))
	}))
	t.Cleanup(first.Close)
	good := a.BaseURL
	a.BaseURL = first.URL
	for i := 0; i < 2; i++ {
		result := s.ConnectGateway(context.Background(), a, fixtureKey, "")
		if !result.Imported || s.reusable(fixtureKey) != "" {
			t.Fatal("lost explicit rejection", i, result.Check)
		}
		first.Close()
	}
	a.BaseURL = good
	if r := s.ConnectGateway(context.Background(), a, fixtureKey, ""); !r.Imported || s.reusable(fixtureKey) == "" {
		t.Fatal("did not clear rejection on success")
	}
}
func TestSameBatchRetryIncludesSelectedCatalog(t *testing.T) {
	b, s, _, stops := fixtureBatch(t)
	b.opts.Mac = true
	models := &catalogProbe{}
	s.ModelsHome = s.CodexHome
	s.Models = models
	writeFile(t, filepath.Join(s.CodexHome, "auth.json"), "{}")
	failed := b.Run([]string{"codex", "models"}, map[string]string{"codex": "***"})
	if failed.Rows[0].Imported || !failed.Rows[0].Selected || !failed.Rows[3].Selected || !failed.Rows[3].Waiting ||
		failed.Rows[3].Imported || models.calls != 0 || *stops != 0 {
		t.Fatal("catalog must follow the selected root config", failed)
	}
	retry := b.Run([]string{"codex", "models"}, map[string]string{"codex": fixtureKey})
	if !retry.Rows[0].Imported || !retry.Rows[3].Imported || s.ModelsStatus().State != ModelsActive || *stops != 1 || models.calls != 1 {
		t.Fatal("lost selected catalog on retry", retry)
	}
}

func TestSameBatchRetryAfterOfflineOrTimeout(t *testing.T) {
	for _, mode := range []string{"offline", "timeout"} {
		t.Run(mode, func(t *testing.T) {
			b, s, _, _ := fixtureBatch(t)
			b.opts.Mac = true
			models := &catalogProbe{}
			s.ModelsHome, s.Models = s.CodexHome, models
			writeFile(t, filepath.Join(s.CodexHome, "auth.json"), "{}")
			b.Run([]string{"codex", "image", "models"}, map[string]string{"image": fixtureKey})
			if mode == "offline" {
				server := httptest.NewServer(http.NotFoundHandler())
				server.Close()
				s.BaseURL = server.URL
				b.Website()
			} else {
				// Expiry delivers no credentials for this still-pending batch.
				b.receive(nil, nil)
			}
			v := b.view()
			if !v.Rows[0].Selected || !v.Rows[1].Imported || !v.Rows[3].Selected || !v.Rows[3].Waiting || models.calls != 0 {
				t.Fatal("selected catalog got ahead of Codex or unrelated image failed", v)
			}
			// Deselecting Codex makes the catalog independent and needs no key.
			if r := b.Run([]string{"models"}, nil).Rows[3]; !r.Imported || models.calls != 1 {
				t.Fatal("catalog-only import was blocked", r)
			}
		})
	}
}

func TestMacImageUpgradeIsSeparateFromConnecting(t *testing.T) {
	for _, tc := range []struct {
		name, key string
		mac, show bool
	}{
		{"mac old with key", fixtureKey, true, true},
		{"mac old without key", "", true, true},
		{"windows keeps separate tab", fixtureKey, false, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			b, s, _, stops := fixtureBatch(t)
			b.opts.Mac = tc.mac
			tool := s.Image.(*fakeImageTool)
			tool.version = "0.10.12"
			if err := tool.Install(context.Background(), s.ImageHome, tc.key); err != nil {
				t.Fatal(err)
			}
			tool.version = "0.10.13"
			dir := filepath.Join(s.ImageHome, "tools", imageToolDirectory)
			history := filepath.Join(dir, "history.txt")
			writeFile(t, history, "keep")
			var requests atomic.Int32
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { requests.Add(1) }))
			defer srv.Close()
			s.BaseURL = srv.URL
			before := b.Choices()
			row := before.Rows[1]
			if row.CanUpdate != tc.show || row.Selected != (tc.key == "") || row.Ready != (tc.key != "") {
				t.Fatal(row)
			}
			if !tc.show {
				if _, err := b.UpdateImage(); err == nil || tool.updates != 0 {
					t.Fatal("unexpected update")
				}
				return
			}
			if tc.key != "" {
				row = b.Run([]string{LinkAppImage}, nil).Rows[1]
				if !row.Imported || !row.CanUpdate || tool.updates != 0 {
					t.Fatal("connecting upgraded the program", row)
				}
			}
			before = b.Choices()
			requests.Store(0)
			tool.err = errors.New("busy")
			if _, err := b.UpdateImage(); err == nil || !reflect.DeepEqual(before, b.view()) {
				t.Fatal("failed update changed selections")
			}
			tool.err = nil
			version, err := b.UpdateImage()
			if err != nil || version != "0.10.13" {
				t.Fatal(err, version)
			}
			before.Rows[1].CanUpdate = false
			if !reflect.DeepEqual(before, b.view()) || !reflect.DeepEqual(before, b.Choices()) {
				t.Fatal("successful update changed selections")
			}
			got, readErr := os.ReadFile(history)
			if _, key := ReadImageStatus(s.ImageHome, tool.version); key != tc.key || readErr != nil || string(got) != "keep" || *stops != 0 || requests.Load() != 0 {
				t.Fatal("update changed credentials, history or other applications")
			}
			if _, err := b.UpdateImage(); err == nil || tool.updates != 2 {
				t.Fatal("updated twice")
			}
		})
	}
}
