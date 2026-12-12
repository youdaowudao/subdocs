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
					writeFile(t, filepath.Join(dir, imageKeySourceName), imageKeyFromAuth)
				}
			}
			before := snapshot(t, root)
			v := b.Choices()
			if len(v.Rows) != 4 || v.Rows[0].Selected != (state != "connected" && state != "shared") || !v.Rows[1].Selected || v.Rows[2].Available || v.Rows[3].Selected {
				t.Fatal(v)
			}
			_, keys := b.inspect()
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
	if x := b.Supply("codex", fixtureKey+"z", ""); x.Rows != nil {
		t.Fatal("unselected link changed the batch")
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
	b.Run([]string{"codex"}, nil)
	if models.calls != 1 || s.ModelsStatus().State == ModelsActive {
		t.Fatal("unselected catalog was re-applied")
	}
}
