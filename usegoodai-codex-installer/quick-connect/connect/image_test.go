package connect

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

type fakeImageTool struct {
	version string
	err     error
	calls   []string
	updates int
}

func (f *fakeImageTool) Version() string { return f.version }

func (f *fakeImageTool) Update(_ context.Context, home string) error {
	f.updates++
	if f.err != nil {
		return f.err
	}
	dir := filepath.Join(home, "tools", imageToolDirectory)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return err
	}
	if err := os.WriteFile(imageProgram(dir), []byte("synthetic executable"), 0700); err != nil {
		return err
	}
	manifest := `{"schema_version":1,"managed_by":"usegoodai-imagines-tool","version":"` + f.version + `","files":{}}`
	return os.WriteFile(filepath.Join(dir, imageManifestName), []byte(manifest), 0o600)
}

func (f *fakeImageTool) Install(_ context.Context, home, key string) error {
	f.calls = append(f.calls, key)
	if f.err != nil {
		return f.err
	}
	dir := filepath.Join(home, "tools", imageToolDirectory)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return err
	}
	if err := os.WriteFile(imageProgram(dir), []byte("synthetic executable"), 0700); err != nil {
		return err
	}
	manifest := `{"schema_version":1,"managed_by":"usegoodai-imagines-tool","version":"` + f.version + `","files":{}}`
	if err := os.WriteFile(filepath.Join(dir, imageManifestName), []byte(manifest), 0o600); err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(dir, imageKeyName), []byte(key), 0o600)
}

// fakeGateway answers /v1/usage and /v1/models like the site does.
func fakeGateway(t *testing.T, usageStatus int, usage string, modelsStatus int, models string) *httptest.Server {
	t.Helper()
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer "+fixtureKey {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		switch r.URL.Path {
		case "/v1/usage":
			w.WriteHeader(usageStatus)
			_, _ = w.Write([]byte(usage))
		case "/v1/models":
			w.WriteHeader(modelsStatus)
			_, _ = w.Write([]byte(models))
		default:
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	t.Cleanup(server.Close)
	return server
}

const (
	imageModels  = `{"object":"list","data":[{"id":"gpt-image-2.5-flare"},{"id":"gpt-image-2.5-sunburst"}]}`
	codingModels = `{"object":"list","data":[{"id":"gpt-6.1-sol"},{"id":"gpt-image-2.5-flare"}]}`
	textModels   = `{"object":"list","data":[{"id":"gpt-6.1-sol"},{"id":"gpt-6.1-terra"}]}`
)

func TestInstallImageMessages(t *testing.T) {
	cases := []struct {
		name         string
		usageStatus  int
		usage        string
		modelsStatus int
		models       string
		key          string
		tone         string
		message      string
		installed    bool
	}{
		{"image group", 200, `{"isValid":true,"remaining":5}`, 200, imageModels, fixtureKey, ToneSuccess, MessageImageInstalled, true},
		{"coding group", 200, `{"isValid":true}`, 200, codingModels, fixtureKey, ToneSuccess, MessageImageInstalled, true},
		{"no gpt-image model", 200, `{"isValid":true}`, 200, textModels, fixtureKey, ToneSuccess, MessageImageInstalled, true},
		{"empty model list", 200, `{"isValid":true}`, 200, `{"data":[]}`, fixtureKey, ToneSuccess, MessageImageInstalled, true},
		{"zero balance still installs", 200, `{"isValid":true,"remaining":0}`, 200, imageModels, fixtureKey, ToneWarning, MessageNoBalance, true},
		{"zero balance: models refused", 200, `{"isValid":true,"remaining":0}`, 403, `{"code":"INSUFFICIENT_BALANCE"}`, fixtureKey, ToneWarning, MessageNoBalance, true},
		{"rejected", 401, `{}`, 200, imageModels, fixtureKey, ToneWarning, MessageRejected, true},
		{"disabled", 200, `{"isValid":false}`, 200, imageModels, fixtureKey, ToneWarning, MessageDisabled, true},
		{"models server error", 200, `{"isValid":true}`, 502, `{}`, fixtureKey, ToneSuccess, MessageImageInstalled, true},
		{"models not JSON", 200, `{"isValid":true}`, 200, `<html>`, fixtureKey, ToneSuccess, MessageImageInstalled, true},
		{"bad format", 200, `{"isValid":true}`, 200, imageModels, "pk-abc", ToneError, MessageBadFormat, false},
		{"empty", 200, `{"isValid":true}`, 200, imageModels, " ", ToneError, MessageImageEmpty, false},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			server := fakeGateway(t, c.usageStatus, c.usage, c.modelsStatus, c.models)
			tool := &fakeImageTool{version: "0.8.2"}
			stops := 0
			home := t.TempDir()
			service := &Service{
				CodexHome:   filepath.Join(home, ".codex"),
				ImageHome:   filepath.Join(home, ".codex"),
				BaseURL:     server.URL,
				Client:      NewHTTPClient(),
				Now:         func() time.Time { return fixedTime },
				StopClients: func() StopResult { stops++; return StopResult{} },
				NamesFile:   filepath.Join(home, "names.json"),
				Image:       tool,
			}
			authPath := filepath.Join(service.CodexHome, "auth.json")
			const codexAuth = "{\"OPENAI_API_KEY\":\"sk-codex-fixture\"}\n"
			if err := os.MkdirAll(service.CodexHome, 0o700); err != nil {
				t.Fatal(err)
			}
			if err := os.WriteFile(authPath, []byte(codexAuth), 0o600); err != nil {
				t.Fatal(err)
			}
			result := service.InstallImage(context.Background(), c.key, "画图")
			if result.Tone != c.tone || result.Message != c.message {
				t.Fatalf("got %s %q\nwant %s %q", result.Tone, result.Message, c.tone, c.message)
			}
			if stops != 0 {
				t.Fatal("installing the image tool must not close Codex")
			}
			if got, err := os.ReadFile(authPath); err != nil || string(got) != codexAuth {
				t.Fatal("installing the image tool changed auth.json")
			}
			if _, err := os.Stat(filepath.Join(service.CodexHome, "config.toml")); err == nil {
				t.Fatal("installing the image tool must not write Codex files")
			}
			if c.installed {
				if len(tool.calls) != 1 || tool.calls[0] != fixtureKey {
					t.Fatalf("installer calls %v", tool.calls)
				}
				if result.Image.State != ImageReady || result.Image.Key != MaskKey(fixtureKey) || result.Image.Name != "画图" {
					t.Fatalf("image card %+v", result.Image)
				}
			} else if len(tool.calls) != 0 {
				t.Fatalf("installer ran for a refused key: %v", tool.calls)
			}
			if (result.Action == ActionOpenSite) != (c.message == MessageImageEmpty) {
				t.Fatalf("action %q", result.Action)
			}
		})
	}
}

func TestInstallImageFailures(t *testing.T) {
	server := fakeGateway(t, 200, `{"isValid":true}`, 200, imageModels)
	home := t.TempDir()
	service := &Service{ImageHome: home, BaseURL: server.URL, Client: NewHTTPClient(), Now: time.Now}

	if got := service.InstallImage(context.Background(), fixtureKey, ""); got.Message != MessageImageNotBundled {
		t.Fatalf("no bundled tool: %q", got.Message)
	}
	service.Image = &fakeImageTool{version: "0.8.2", err: errors.New("目标目录无法确认归属")}
	got := service.InstallImage(context.Background(), fixtureKey, "")
	if got.Tone != ToneError || got.Message != "写入生图工具失败：目标目录无法确认归属。" {
		t.Fatalf("installer failure: %s %q", got.Tone, got.Message)
	}
}

func TestReadImageStatus(t *testing.T) {
	writeTool := func(t *testing.T, home, manifest, key, source string) {
		dir := filepath.Join(home, "tools", imageToolDirectory)
		if manifest != "" {
			writeFile(t, imageProgram(dir), "fixture")
			writeFile(t, filepath.Join(dir, imageManifestName), manifest)
		}
		if key != "" {
			writeFile(t, filepath.Join(dir, imageKeyName), key+"\n")
		}
		if source != "" {
			writeFile(t, filepath.Join(dir, imageKeySourceName), source)
		}
	}
	managed := func(version string) string {
		return `{"managed_by":"usegoodai-imagines-tool","version":"` + version + `"}`
	}
	cases := []struct {
		name, manifest, key, source, auth string
		want                              ImageStatus
	}{
		{"not installed", "", "", "", "", ImageStatus{State: ImageNone, Bundled: "0.8.2"}},
		{"ready", managed("0.8.2"), fixtureKey, "dedicated-image-key", "",
			ImageStatus{State: ImageReady, Version: "0.8.2", Bundled: "0.8.2", Key: MaskKey(fixtureKey)}},
		{"older version", managed("0.8.1"), fixtureKey, "", "",
			ImageStatus{State: ImageOutdated, Version: "0.8.1", Bundled: "0.8.2", Key: MaskKey(fixtureKey), UpdateAvailable: true}},
		{"older without key still offers upgrade", managed("0.8.1"), "", "", "",
			ImageStatus{State: ImageNoKey, Version: "0.8.1", Bundled: "0.8.2", UpdateAvailable: true}},
		{"newer than bundled", managed("0.10.0"), fixtureKey, "", "",
			ImageStatus{State: ImageReady, Version: "0.10.0", Bundled: "0.8.2", Key: MaskKey(fixtureKey)}},
		{"key missing", managed("0.8.2"), "", "", "",
			ImageStatus{State: ImageNoKey, Version: "0.8.2", Bundled: "0.8.2"}},
		{"key shared with Codex", managed("0.8.2"), "", "auth-json", `{"OPENAI_API_KEY":"` + fixtureKey + `"}`,
			ImageStatus{State: ImageReady, Version: "0.8.2", Bundled: "0.8.2", Key: MaskKey(fixtureKey), Shared: true}},
		{"foreign manifest", `{"managed_by":"someone"}`, fixtureKey, "", "", ImageStatus{State: ImageUnmanaged, Bundled: "0.8.2"}},
		{"broken manifest", `{`, fixtureKey, "", "", ImageStatus{State: ImageUnmanaged, Bundled: "0.8.2"}},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			home := t.TempDir()
			writeTool(t, home, c.manifest, c.key, c.source)
			if c.auth != "" {
				writeFile(t, filepath.Join(home, "auth.json"), c.auth)
			}
			got, _ := ReadImageStatus(home, "0.8.2")
			if got != c.want {
				t.Fatalf("got %+v\nwant %+v", got, c.want)
			}
		})
	}
}

func TestImageCodexHomeFollowsCodexHome(t *testing.T) {
	t.Setenv("CODEX_HOME", " /tmp/somewhere/.codex-x ")
	if got, _ := ImageCodexHome(); got != filepath.Clean("/tmp/somewhere/.codex-x") {
		t.Fatalf("got %q", got)
	}
}

func TestInstallFailureHidesKey(t *testing.T) {
	output := "将安装图片工具\n安装失败：无法保存 " + fixtureKey + "：拒绝访问\n本次操作未完成；写入前已停止或已恢复本次修改。\n"
	got := installFailure(output, fixtureKey)
	if strings.Contains(got, fixtureKey) || !strings.Contains(got, MaskKey(fixtureKey)) {
		t.Fatalf("got %q", got)
	}
}

// TestBundledImageToolInstallsRelease runs the actual program for this OS
// into a temporary CODEX_HOME, including key-preserving upgrades.
func TestBundledImageToolInstallsRelease(t *testing.T) {
	versionData, err := os.ReadFile(filepath.Join(installerRoot(t), "..", "docs", "public", "install", "usegoodai-imagines-tool", "latest.json"))
	if err != nil {
		t.Fatal(err)
	}
	var manifest struct {
		Version string `json:"version"`
	}
	if err := json.Unmarshal(versionData, &manifest); err != nil {
		t.Fatal(err)
	}
	release := manifest.Version
	suffix := ""
	if runtime.GOOS == "windows" {
		suffix = ".exe"
	}
	name := fmt.Sprintf("usegoodai-imagines-tool-v%s-%s-%s%s", release, runtime.GOOS, runtime.GOARCH, suffix)
	path := filepath.Join(installerRoot(t), "..", "docs", "public", "install", "usegoodai-imagines-tool", "releases", "v"+release, name)
	program, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	sum := sha256.Sum256(program)
	tool := &BundledImageTool{Program: program, Release: release, SHA256: hex.EncodeToString(sum[:]), CacheDir: t.TempDir()}

	home := filepath.Join(t.TempDir(), ".codex")
	if err := tool.Install(context.Background(), home, fixtureKey); err != nil {
		t.Fatal(err)
	}
	status, key := ReadImageStatus(home, release)
	if status.State != ImageReady || status.Version != release || key != fixtureKey {
		t.Fatalf("after install: %+v", status)
	}
	skill := filepath.Join(home, "skills", "usegoodai-image-video")
	for _, name := range []string{"SKILL.md", "references/images.md", "references/speech.md"} {
		data, err := os.ReadFile(filepath.Join(skill, filepath.FromSlash(name)))
		if err != nil || strings.Contains(string(data), "{{USEGOODAI_IMAGE_TOOL}}") {
			t.Fatalf("invalid installed Skill %s: %v", name, err)
		}
	}
	if _, err := os.Stat(filepath.Join(home, "skills", "usegoodai-image-generation")); !os.IsNotExist(err) {
		t.Fatalf("old official Skill should not exist: %v", err)
	}
	// Running again replaces the key, as the tool does on every install.
	other := "sk-second_fixture_key_0123456789abcdef"
	if err := tool.Install(context.Background(), home, other); err != nil {
		t.Fatal(err)
	}
	if _, key := ReadImageStatus(home, release); key != other {
		t.Fatalf("key not replaced: %q", key)
	}
	if err := tool.Update(context.Background(), home); err != nil {
		t.Fatal(err)
	}
	if _, key := ReadImageStatus(home, release); key != other {
		t.Fatal("upgrade changed the saved key")
	}
	if err := os.Remove(filepath.Join(home, "tools", imageToolDirectory, imageKeyName)); err != nil {
		t.Fatal(err)
	}
	if err := tool.Update(context.Background(), home); err != nil {
		t.Fatal(err)
	}
	if status, key := ReadImageStatus(home, release); status.State != ImageNoKey || key != "" {
		t.Fatalf("upgrade without a key did not complete: %+v", status)
	}

	tool.SHA256 = strings.Repeat("0", 64)
	if err := tool.Install(context.Background(), home, fixtureKey); err == nil || !strings.Contains(err.Error(), "校验不通过") {
		t.Fatalf("tampered program accepted: %v", err)
	}
}

func TestUpdateImage(t *testing.T) {
	server := fakeGateway(t, 200, `{"isValid":true,"remaining":5}`, 200, imageModels)
	home := t.TempDir()
	codexHome := filepath.Join(home, ".codex")
	old := &fakeImageTool{version: "0.8.1"}
	if err := old.Install(context.Background(), codexHome, fixtureKey); err != nil {
		t.Fatal(err)
	}
	tool := &fakeImageTool{version: "0.8.2"}
	service := &Service{
		CodexHome: codexHome,
		ImageHome: codexHome,
		BaseURL:   server.URL,
		Client:    NewHTTPClient(),
		Now:       func() time.Time { return fixedTime },
		NamesFile: filepath.Join(home, "names.json"),
		Image:     tool,
	}
	if status := service.ImageStatus(); status.State != ImageOutdated {
		t.Fatalf("before: %+v", status)
	}
	result := service.UpdateImage(context.Background())
	if result.Tone != ToneSuccess || tool.updates != 1 || len(tool.calls) != 0 || result.Image.State != ImageReady {
		t.Fatalf("update: %+v calls %v", result, tool.calls)
	}

	empty := &Service{ImageHome: t.TempDir(), Image: tool, Now: service.Now}
	if result := empty.UpdateImage(context.Background()); result.Message != MessageImageNotInstalled || result.Action != ActionOpenSite {
		t.Fatalf("no key: %+v", result)
	}
}

func TestInstallArgumentsPassTheKeyFlagFrom092(t *testing.T) {
	for bundled, want := range map[string]string{
		"0.9.1": "install",
		"0.9.2": "install --key-stdin",
		"1.0.0": "install --key-stdin",
	} {
		if got := strings.Join(installArguments(bundled), " "); got != want {
			t.Errorf("installArguments(%q) = %q, want %q", bundled, got, want)
		}
	}
}

func TestImageUpgradeDoesNotNeedKeyValidationOrANewKey(t *testing.T) {
	for _, saved := range []bool{true, false} {
		t.Run(fmt.Sprint(saved), func(t *testing.T) {
			home := t.TempDir()
			old := &fakeImageTool{version: "0.9.1"}
			if err := old.Install(context.Background(), home, fixtureKey); err != nil {
				t.Fatal(err)
			}
			keyPath := filepath.Join(home, "tools", imageToolDirectory, imageKeyName)
			if !saved {
				if err := os.Remove(keyPath); err != nil {
					t.Fatal(err)
				}
			}
			var requests atomic.Int32
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				requests.Add(1)
				w.WriteHeader(http.StatusForbidden)
			}))
			defer server.Close()
			tool := &fakeImageTool{version: "0.9.2"}
			service := &Service{ImageHome: home, CodexHome: home, Image: tool, BaseURL: server.URL,
				Client: NewHTTPClient(), Now: time.Now, NamesFile: filepath.Join(t.TempDir(), "names.json")}
			result := service.UpdateImage(context.Background())
			if requests.Load() != 0 {
				t.Fatalf("file upgrade attempted %d key-validation requests", requests.Load())
			}
			if result.Tone == ToneError || tool.updates != 1 || len(tool.calls) != 0 {
				t.Fatalf("upgrade did not use the key-preserving path: %+v, updates=%d", result, tool.updates)
			}
			if saved {
				data, err := os.ReadFile(keyPath)
				if err != nil || string(data) != fixtureKey {
					t.Fatal("upgrade changed the saved key")
				}
			} else if _, err := os.Stat(keyPath); !errors.Is(err, os.ErrNotExist) {
				t.Fatal("upgrade created a key")
			}
		})
	}
}

func TestImageDedicatedKeyOnly(t *testing.T) {
	service, _ := newTestService(t, 403, `{"code":"ACCESS_DENIED"}`, StopResult{})
	service.ImageHome = service.CodexHome
	tool := &fakeImageTool{version: "0.9.9"}
	service.Image = tool
	dir := filepath.Join(service.ImageHome, "tools", imageToolDirectory)
	manifest := filepath.Join(dir, imageManifestName)
	source := filepath.Join(dir, imageKeySourceName)
	auth := filepath.Join(service.CodexHome, "auth.json")
	writeFile(t, auth, AuthContent(fixtureKey))
	writeFile(t, manifest, `{"managed_by":"usegoodai-imagines-tool","version":"0.8.4","files":{"tool/key-source":"old","tool/other":"retained"}}`)
	writeFile(t, imageProgram(dir), "fixture")
	writeFile(t, source, imageKeyFromAuth)
	writeFile(t, filepath.Join(dir, "history"), "retained")
	r := service.InstallImage(context.Background(), "demo-image-new-1234", "")
	if !r.Imported || !strings.Contains(r.Message, "当前 IP") || r.Image.Shared || len(tool.calls) != 0 || r.Image.Version != "0.8.4" {
		t.Fatal(r)
	}
	hashes := readJSON(t, manifest)["files"].(map[string]any)
	if hashes["tool/other"] != "retained" || hashes["tool/key-source"] != fmt.Sprintf("%x", sha256.Sum256([]byte(imageDedicated))) || readFile(t, auth) != AuthContent(fixtureKey) {
		t.Fatal("manifest or programming key corrupted")
	}
	before := readFile(t, manifest)
	if r = service.InstallImage(context.Background(), fixtureKey+"x", ""); !r.Imported || readFile(t, manifest) != before || readFile(t, filepath.Join(dir, "history")) != "retained" {
		t.Fatal("reinstallation on key update")
	}
}
