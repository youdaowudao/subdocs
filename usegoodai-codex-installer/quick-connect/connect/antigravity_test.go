package connect

import (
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
	"testing"
	"time"
)

type agTestEnv struct {
	values map[string]antigravityEnvValue
	fail   bool
}

type agTestPlatform struct {
	agTestEnv
	issue, refreshErr error
	refreshes         int
	beforeWrite       func()
	afterWrite        func()
	onRefresh         func()
	opened            string
}

func (e *agTestPlatform) CheckCompatibility() error { return e.issue }
func (e *agTestPlatform) Refresh() error {
	e.refreshes++
	if e.onRefresh != nil {
		e.onRefresh()
	}
	return e.refreshErr
}
func (e *agTestPlatform) Write(expected, v map[string]antigravityEnvValue) error {
	if e.beforeWrite != nil {
		e.beforeWrite()
	}
	if err := e.agTestEnv.Write(expected, v); err != nil {
		return err
	}
	if e.afterWrite != nil {
		e.afterWrite()
	}
	return nil
}
func (e *agTestPlatform) OpenApp(path string) error { e.opened = path; return nil }

func antigravityTestGateway(t *testing.T) (*Antigravity, *agTestPlatform, *int) {
	t.Helper()
	requests := 0
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requests++
		_ = json.NewEncoder(w).Encode(map[string]any{"models": []map[string]string{{"name": "models/gemini-3.8-flash"}}})
	}))
	t.Cleanup(server.Close)
	store := &agTestPlatform{agTestEnv: agTestEnv{values: map[string]antigravityEnvValue{}}}
	return &Antigravity{Dir: t.TempDir(), BaseURL: server.URL, Client: server.Client(), Store: store, Now: time.Now}, store, &requests
}

func TestAntigravityWindowsRefreshSeparatesPersistence(t *testing.T) {
	a, store, requests := antigravityTestGateway(t)
	store.refreshErr = errors.New("notification timeout")
	store.onRefresh = func() {
		if a.Status().State != StateUseGoodAI {
			t.Error("notification occurred before the profile and registry were committed")
		}
	}
	r := a.Connect(context.Background(), "sk-fake-refresh-fixture", "", "")
	if r.Tone != ToneWarning || r.Antigravity.State != StateUseGoodAI || !strings.Contains(r.Message, "注销") || store.refreshes != 1 || *requests != 1 {
		t.Fatalf("persistence and notification were conflated: %+v", r)
	}
	if strings.Contains(r.Message, "接入成功") {
		t.Fatal("notification failure presented as live connection")
	}
	store.onRefresh = func() {
		if _, err := os.Stat(a.profilePath()); !os.IsNotExist(err) {
			t.Error("restore notification occurred before the profile was removed")
		}
	}
	r = a.Restore()
	if r.Tone != ToneWarning || !strings.Contains(r.Message, "注销") || len(store.values) != 0 || store.refreshes != 2 {
		t.Fatalf("restore notification timeout lost persisted result: %+v", r)
	}
}

func TestAntigravityWindowsExternalPolicyBlocksConnect(t *testing.T) {
	a, store, requests := antigravityTestGateway(t)
	store.issue = errors.New("检测到 Antigravity 系统管理员配置")
	r := a.Connect(context.Background(), "sk-fake-policy-fixture", "", "")
	if r.Tone != ToneError || r.Antigravity.State != StateOther || r.Antigravity.Issue == "" || *requests != 0 || len(store.values) != 0 || store.refreshes != 0 {
		t.Fatalf("external policy was ignored: %+v", r)
	}
	store.issue = nil
	if r := a.Connect(context.Background(), "sk-fake-policy-fixture", "", ""); r.Tone != ToneSuccess {
		t.Fatal(r.Message)
	}
	// Restore our own values even if a group policy was installed later.
	store.issue = errors.New("检测到 Antigravity 系统管理员配置")
	if r := a.Restore(); r.Tone != ToneSuccess || len(store.values) != 0 || r.Antigravity.Issue == "" {
		t.Fatal("cannot restore our configuration without touching policy", r.Message)
	}
}

func TestAntigravityWindowsExternalCredentialConflict(t *testing.T) {
	a, store, _ := antigravityTestGateway(t)
	if r := a.Connect(context.Background(), "sk-fake-first-fixture", "", ""); r.Tone != ToneSuccess {
		t.Fatal(r.Message)
	}
	before, _ := os.ReadFile(a.profilePath())
	store.values["AGY_LLM_GATEWAY_URL"] = antigravityEnvValue{Value: "https://other.example", Type: 1, Present: true}
	current, _ := store.Read()
	r := a.Restore()
	after, _ := os.ReadFile(a.profilePath())
	if r.Tone != ToneError || r.Antigravity.Issue == "" || !reflect.DeepEqual(store.values, current) || string(after) != string(before) {
		t.Fatal("restore overwrote later changes", r)
	}
	if r := a.Connect(context.Background(), "sk-fake-second-key", "", ""); !r.Imported || store.values[antigravityVariables[0]].Value != a.BaseURL {
		t.Fatal("explicit import refused", r)
	}
	if r := a.Restore(); r.Tone != ToneSuccess || len(store.values) != 0 {
		t.Fatal("restore mixed gateway credentials", r)
	}
}

func TestAntigravityFirstRestoreTarget(t *testing.T) {
	for _, test := range []string{"intact", "corrupt", "missing-same-key"} {
		t.Run(test, func(t *testing.T) {
			a, store, _ := antigravityTestGateway(t)
			store.values[antigravityVariables[0]] = antigravityEnvValue{Value: "https://prior.example", Type: 1, Present: true}
			store.values[antigravityVariables[1]] = antigravityEnvValue{Value: "prior_synthetic_key", Type: 1, Present: true}
			original, _ := store.Read()
			if r := a.Connect(context.Background(), fixtureKey, "", ""); !r.Imported {
				t.Fatal(r.Message)
			}
			store.values[antigravityVariables[0]] = antigravityEnvValue{Value: "https://changed.example", Type: 1, Present: true}
			next := fixtureKey + "x"
			switch test {
			case "corrupt":
				writeFile(t, a.profilePath(), "{")
			case "missing-same-key":
				if err := os.Remove(a.profilePath()); err != nil {
					t.Fatal(err)
				}
				next = fixtureKey
			}
			if r := a.Connect(context.Background(), next, "", ""); !r.Imported {
				t.Fatal(r.Message)
			}
			if r := a.Restore(); r.Tone != ToneSuccess {
				t.Fatal(r.Message)
			}
			if test == "intact" && !reflect.DeepEqual(store.values, original) || test != "intact" && len(store.values) > 0 {
				t.Fatal("incorrect first restore target")
			}
		})
	}
}

func TestAntigravityNoListAndBrokenRecord(t *testing.T) {
	for _, tc := range []struct {
		code       int
		body, note string
	}{{401, `{"code":"INVALID_API_KEY"}`, "已删除"}, {403, `{"code":"ACCESS_DENIED"}`, "IP"}, {403, `{"code":"INSUFFICIENT_BALANCE"}`, "余额不足"}, {429, `{"code":"API_KEY_QUOTA_EXHAUSTED"}`, "额度已用完"}, {502, `{}`, "502"}} {
		a, store, _ := antigravityTestGateway(t)
		server, _ := fakeUsage(t, tc.code, tc.body)
		a.BaseURL = server.URL
		store.values[antigravityVariables[3]] = antigravityEnvValue{Present: true, Type: 1, Value: "stale"}
		writeFile(t, a.profilePath(), "{broken")
		s := &Service{}
		r := s.ConnectGateway(context.Background(), a, fixtureKey, "")
		if (s.reusable(fixtureKey) == "") != (tc.code == 401) {
			t.Fatal("unexpected reuse of explicit refusal", tc.note)
		}
		if !r.Imported || r.Tone != ToneWarning || !strings.Contains(r.Message, tc.note) || store.values[antigravityVariables[3]].Present || a.LocalKey() != fixtureKey {
			t.Fatal("lookup blocked write", r)
		}
		if e := os.Remove(a.profilePath()); e != nil {
			t.Fatal(e)
		}
		if a.Status().State != StateUseGoodAI {
			t.Fatal("lost state without helper history")
		}
		server.Close()
		if r := a.Connect(context.Background(), fixtureKey+"x", "", ""); !r.Imported || !strings.Contains(r.Message, "网络异常") {
			t.Fatal(r)
		}
		if r := a.Restore(); r.Tone != ToneSuccess || len(store.values) != 0 {
			t.Fatal("restored our own gateway", r)
		}
	}
}

func TestAntigravityWindowsRestoreAfterExternalFullReset(t *testing.T) {
	a, store, _ := antigravityTestGateway(t)
	if r := a.Connect(context.Background(), "sk-fake-reset-fixture", "", ""); r.Tone != ToneSuccess {
		t.Fatal(r.Message)
	}
	for _, name := range antigravityVariables {
		delete(store.values, name)
	}
	r := a.Restore()
	if r.Tone != ToneSuccess || r.Antigravity.State != StateNone || len(store.values) != 0 {
		t.Fatalf("stale profile could not be restored after a full reset: %+v", r)
	}
}

func TestAntigravityWindowsProfileFailureRollsBack(t *testing.T) {
	a, store, _ := antigravityTestGateway(t)
	store.values["AGY_LLM_GATEWAY_URL"] = antigravityEnvValue{Value: "https://older.example", Type: 2, Present: true}
	old, _ := store.Read()
	store.afterWrite = func() {
		store.afterWrite = nil
		if err := os.Mkdir(a.profilePath(), 0700); err != nil {
			t.Fatal(err)
		}
	}
	r := a.Connect(context.Background(), "sk-fake-rollback", "", "")
	if r.Tone != ToneError || !reflect.DeepEqual(store.values, old) || store.refreshes != 1 {
		t.Fatalf("profile failure did not restore old registry state: %+v", r)
	}
}

func TestAntigravityWindowsWriteChecksOriginalSnapshot(t *testing.T) {
	a, store, _ := antigravityTestGateway(t)
	external := antigravityEnvValue{Value: "https://changed.example", Type: 1, Present: true}
	store.beforeWrite = func() {
		store.beforeWrite = nil
		store.values["AGY_LLM_GATEWAY_URL"] = external
	}
	r := a.Connect(context.Background(), "sk-fake-concurrent", "", "")
	if r.Tone != ToneError || store.values["AGY_LLM_GATEWAY_URL"] != external || len(store.values) != 1 || store.refreshes != 0 {
		t.Fatalf("concurrent edit overwritten: %+v", r)
	}
	if _, err := os.Stat(a.profilePath()); !os.IsNotExist(err) {
		t.Fatal("failed write created a profile")
	}
}

func TestAntigravityWindowsRollbackDoesNotOverwriteExternalChange(t *testing.T) {
	a, store, _ := antigravityTestGateway(t)
	external := antigravityEnvValue{Value: "https://changed.example", Type: 1, Present: true}
	store.afterWrite = func() {
		store.afterWrite = nil
		store.values["AGY_LLM_GATEWAY_URL"] = external
		if err := os.Mkdir(a.profilePath(), 0700); err != nil {
			t.Fatal(err)
		}
	}
	r := a.Connect(context.Background(), "sk-fake-concurrent", "", "")
	if r.Tone != ToneError || !strings.Contains(r.Message, "回退失败") || store.values["AGY_LLM_GATEWAY_URL"] != external || store.refreshes != 0 {
		t.Fatalf("rollback overwrote concurrent external edit: %+v", r)
	}
}

func TestAntigravityWindowsOpenUsesNativeLauncher(t *testing.T) {
	a, store, _ := antigravityTestGateway(t)
	app, _ := fixtureAntigravityApp(t, t.TempDir())
	if r := a.Connect(context.Background(), "sk-fake-open-fixture", "", app); r.Tone != ToneSuccess {
		t.Fatal(r.Message)
	}
	store.refreshErr = errors.New("notification timeout")
	if r := a.Open(app); r.Tone != ToneWarning || store.opened != "" {
		t.Fatalf("open proceeded with stale environment: %+v", r)
	}
	store.refreshErr = nil
	if r := a.Open(app); r.Tone != ToneSuccess || store.opened == "" {
		t.Fatalf("normal OS launcher was not selected: %+v", r)
	}
}

func (e *agTestEnv) Read() (map[string]antigravityEnvValue, error) {
	v := map[string]antigravityEnvValue{}
	for k, x := range e.values {
		v[k] = x
	}
	return v, nil
}
func (e *agTestEnv) Write(expected, v map[string]antigravityEnvValue) error {
	if e.fail {
		return errors.New("test failure")
	}
	for _, k := range antigravityVariables {
		if e.values[k] != expected[k] {
			return errors.New("test external edit")
		}
	}
	for _, k := range antigravityVariables {
		x := v[k]
		if x.Present {
			e.values[k] = x
		} else {
			delete(e.values, k)
		}
	}
	return nil
}
func TestAntigravityConnectAndRestore(t *testing.T) {
	var requests int
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requests++
		if r.Method != "GET" || r.URL.Path != "/v1beta/models" {
			t.Error("not native model list")
			w.WriteHeader(404)
			return
		}
		if r.Header.Get("Authorization") == "Bearer sk-invalid" {
			w.WriteHeader(401)
			return
		}
		if !strings.HasPrefix(r.Header.Get("Authorization"), "Bearer sk-ag-") {
			t.Error("key missing")
		}
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"models":[{"name":"models/gemini-4-hydrogen","supportedGenerationMethods":["generateContent"]},{"name":"models/gemini-3.8-flash"},{"name":"models/gemini-3.8-flash"},{"name":"models/gemini-3-pro-image"},{"name":"models/gpt-test"},{"name":"models/gemini-embedding"}]}`))
	}))
	defer srv.Close()
	store := &agTestEnv{values: map[string]antigravityEnvValue{"AGY_LLM_GATEWAY_URL": {Value: "https://previous.example", Type: 2, Present: true}, "UNRELATED": {Value: "untouched", Present: true}}}
	a := &Antigravity{Dir: t.TempDir(), BaseURL: srv.URL, Client: srv.Client(), Store: store, Now: time.Now}
	ctx := context.Background()
	if r := a.Connect(ctx, "sk-invalid", "", ""); r.Tone != ToneError {
		t.Fatal(r.Message)
	}
	if _, err := os.Stat(a.profilePath()); !os.IsNotExist(err) {
		t.Fatal("invalid key changed profile")
	}
	if r := a.Connect(ctx, "sk-ag-first-fixture", "测试", ""); r.Tone != ToneSuccess || r.Antigravity.Models != 2 || r.Antigravity.Name != "测试" || strings.Contains(r.Message, "sk-ag-first-fixture") {
		t.Fatalf("bad result %+v", r)
	} else if strings.Contains(r.Message, "个 Gemini 模型") || !strings.Contains(r.Message, "已保存 UseGoodAI 接入配置") {
		t.Fatalf("model directory must not be presented as verified model count: %q", r.Message)
	}
	if store.values["AGY_LLM_GATEWAY_MODELS"].Value != "gemini-3.8-flash,gemini-4-hydrogen" || store.values["AGY_LLM_GATEWAY_WIRE_PROTOCOL"].Value != "genai" {
		t.Fatal("wrong native config")
	}
	if r := a.Connect(ctx, "sk-ag-second-fixture", "second", ""); r.Tone != ToneSuccess {
		t.Fatal(r.Message)
	}
	old, _ := os.ReadFile(a.profilePath())
	store.fail = true
	if r := a.Connect(ctx, "sk-ag-third-fixture", "", ""); r.Tone != ToneError {
		t.Fatal("failed write accepted")
	}
	now, _ := os.ReadFile(a.profilePath())
	if string(now) != string(old) {
		t.Fatal("failed connection replaced profile")
	}
	store.fail = false
	store.values["AGY_LLM_GATEWAY_MODELS"] = antigravityEnvValue{Value: "external-edit", Type: 1, Present: true}
	if r := a.Restore(); r.Tone != ToneSuccess {
		t.Fatal(r.Message)
	}
	if v := store.values["AGY_LLM_GATEWAY_URL"]; v.Value != "https://previous.example" || v.Type != 2 {
		t.Fatal("original env not restored")
	}
	if store.values["AGY_LLM_GATEWAY_MODELS"].Value != "external-edit" || store.values["UNRELATED"].Value != "untouched" {
		t.Fatal("unrelated or later edits lost")
	}
	if _, ok := store.values["AGY_LLM_GATEWAY_API_KEY"]; ok {
		t.Fatal("assistant key retained")
	}
	if requests != 3 {
		t.Fatalf("queries %d", requests)
	}
}
func TestAntigravityNativeModelsFiltering(t *testing.T) {
	got := AntigravityModels([]string{"gemini-4-hydrogen", "models/gemini-3.8-flash", "gemini-foo,bar", "gemini-tts", "gemini-3.8-flash", "claude", "gemini-image"})
	if !reflect.DeepEqual(got, []string{"gemini-3.8-flash", "gemini-4-hydrogen"}) {
		t.Fatal(got)
	}
	for _, raw := range []string{"v=1&app=antigravity", "v=2&app=antigravity&base_url=http://evil.example"} {
		if _, e := ParseImportLink("usegoodai://import?" + raw + "&key=sk-unit-test-fixture"); e == LinkOK {
			t.Fatal("accepted invalid link")
		}
	}
	link, e := ParseImportLink("usegoodai://import?v=2&app=antigravity&key=sk-unit-test-fixture&name=test")
	if e != LinkOK || link.App != LinkAppAntigravity || link.NeedsTarget {
		t.Fatal(link, e)
	}
}
func TestAntigravityProfileWithoutStore(t *testing.T) {
	s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_ = json.NewEncoder(w).Encode(map[string]any{"models": []map[string]string{{"name": "models/gemini-3.8-flash"}}})
	}))
	defer s.Close()
	a := &Antigravity{Dir: t.TempDir(), BaseURL: s.URL, Client: s.Client(), Now: time.Now}
	app, _ := fixtureAntigravityApp(t, t.TempDir())
	if r := a.Connect(context.Background(), "sk-local-test-fixture", "", app); r.Tone != ToneSuccess || !r.Antigravity.AppDetected {
		t.Fatal(r.Message)
	}
	p, e := a.read()
	if e != nil || p.Key != "sk-local-test-fixture" || p.Models[0] != "gemini-3.8-flash" {
		t.Fatal("profile error")
	}
	if r := a.Restore(); r.Tone != ToneSuccess || r.Antigravity.State != StateNone {
		t.Fatal(r)
	}
}

func fixtureAntigravityApp(t *testing.T, root string) (string, string) {
	t.Helper()
	bin := filepath.Join(root, "antigravity")
	resources := filepath.Join(root, "resources")
	if runtime.GOOS == "windows" {
		bin = filepath.Join(root, "Antigravity.exe")
	} else if runtime.GOOS == "darwin" {
		bin = filepath.Join(root, "Antigravity.app", "Contents", "MacOS", "Antigravity")
		resources = filepath.Join(root, "Antigravity.app", "Contents", "Resources")
	}
	for _, dir := range []string{filepath.Dir(bin), resources} {
		if err := os.MkdirAll(dir, 0700); err != nil {
			t.Fatal(err)
		}
	}
	marker := filepath.Join(resources, "app.asar")
	for _, path := range []string{bin, marker} {
		if err := os.WriteFile(path, []byte("fixture"), 0700); err != nil {
			t.Fatal(err)
		}
	}
	return bin, marker
}

func TestAntigravityDetectionRequiresOfficialAppLayout(t *testing.T) {
	bin, marker := fixtureAntigravityApp(t, t.TempDir())
	if got, err := resolveAntigravityPath(bin); err != nil || got == "" {
		t.Fatalf("valid layout: %q %v", got, err)
	}
	if err := os.Remove(marker); err != nil {
		t.Fatal(err)
	}
	if _, err := resolveAntigravityPath(bin); err == nil {
		t.Fatal("same-named IDE or incomplete installation must not count as App")
	}
}
