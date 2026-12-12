package main

import (
	"context"
	"encoding/json"
	"io/fs"
	"os"
	"path/filepath"
	"reflect"
	"runtime"
	"strings"
	"testing"

	"usegoodai-quick-connect/connect"
	"usegoodai-quick-connect/frontend"
)

func TestWindowLoadsPickerAndNoTerminal(t *testing.T) {
	f := frontend.MacFiles{}
	for _, name := range []string{"index.html", "quick.css", "quick.js", "mac.js", "logo.png"} {
		raw, err := fs.ReadFile(f, name)
		if err != nil || len(raw) == 0 {
			t.Fatal(name, err)
		}
		if name == "index.html" && (!strings.Contains(string(raw), "quick.js") || !strings.Contains(string(raw), "mac.js")) {
			t.Error("picker missing")
		}
	}
	if _, err := f.Open("app.js"); err == nil {
		t.Error("unexpected Windows page")
	}
}

func TestLinkQueueAndParsing(t *testing.T) {
	var dispatched []string
	a := &App{service: &connect.Service{CodexHome: t.TempDir()}, emit: func(s string) { dispatched = append(dispatched, s) }}
	first := "usegoodai://import?v=2&app=image&key=synthetic_credential"
	second := "usegoodai://import?v=1&app=codex&key=synthetic_credential"
	a.receive(first)
	a.receive(second)
	if len(dispatched) != 0 || !reflect.DeepEqual(a.TakeLaunchLinks(), []string{first, second}) || len(a.TakeLaunchLinks()) > 0 {
		t.Fatal("cold start link lost or duplicated")
	}
	a.receive(first)
	if !reflect.DeepEqual(dispatched, []string{first}) {
		t.Fatal("warm start link delivery")
	}
	if p := a.ParseLink(first); !p.OK || p.App != "image" || p.NeedsTarget {
		t.Fatal("image misrouted")
	}
	if p := a.ParseLink(second); !p.OK || !p.NeedsTarget {
		t.Fatal("legacy link lost choice")
	}
	for _, raw := range []string{"", first + "&url=https://example.invalid", first + "&key=synthetic_credential", strings.Replace(first, "v=2", "v=99", 1)} {
		if p := a.ParseLink(raw); p.OK || p.Key != "" {
			t.Error("invalid link accepted")
		}
	}
}
func TestNativeGatewayCredentialsAndReadBack(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("POSIX script adapter")
	}
	dir := filepath.Join(t.TempDir(), "中文 user's files")
	cfg := filepath.Join(dir, ".gemini/config/config.json")
	if err := os.MkdirAll(filepath.Dir(cfg), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Join(dir, ".local/bin"), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, ".local/bin/agy"), []byte{}, 0700); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(dir, "script.sh")
	g := gateway{home: dir, path: path, service: &connect.Service{BaseURL: connect.BaseURL}}
	setup := func(script string) {
		t.Helper()
		if err := os.WriteFile(path, []byte(script), 0700); err != nil {
			t.Fatal(err)
		}
	}
	put := func(url string) {
		raw, _ := json.Marshal(map[string]any{"gateway": map[string]any{"enabled": true, "wireProtocol": "genai", "url": url, "apiKey": "synthetic_credential"}})
		if err := os.WriteFile(cfg, raw, 0600); err != nil {
			t.Fatal(err)
		}
	}
	put("https://api.usegoodai.com.example.invalid")
	if g.LocalKey() != "" {
		t.Fatal("foreign credential")
	}
	setup("echo '已保存 UseGoodAI'\n")
	if r := g.Connect(context.Background(), "synthetic_credential", "", ""); r.Imported {
		t.Fatal("script success alone cannot prove import")
	}
	put(connect.BaseURL)
	if g.LocalKey() != "synthetic_credential" || !g.Status().CLIDetected {
		t.Fatal("native credential or client missing")
	}
	setup("exit 1\n")
	if g.Status().State == connect.StateUseGoodAI {
		t.Error("must check effective status")
	}
	setup(`set -e
test "$CODEX_HOME" = "$HOME/.codex"
test -z "$GEMINI_HOME"
if [[ "$1" == status ]];then echo '已保存 UseGoodAI'; exit; fi
test "$#" = 2 && test "$1" = connect && test "$2" = --from-assistant
read -r credential
test "$credential" = synthetic_credential
echo '提示：余额不足。'`)
	t.Setenv("CODEX_HOME", "incorrect")
	t.Setenv("GEMINI_HOME", "incorrect")
	got := g.Connect(context.Background(), "synthetic_credential", "", "")
	if !got.Imported || !strings.Contains(got.Message, "余额不足") || strings.Contains(got.Message, "synthetic") {
		t.Fatal("offline readback or secret redaction")
	}
}

func TestLegacyMacGatewayKeyIsInputOnly(t *testing.T) {
	const appKey = "synthetic_desktop_credential"
	const cliKey = "synthetic_terminal_credential"
	app := `{"key":"` + appKey + `","models":["gemini-3.8-flash"],"name":"旧版"}`
	const bash = "# UseGoodAI Antigravity CLI\nexport AGY_LLM_GATEWAY_URL=" + connect.BaseURL +
		"\nexport AGY_LLM_GATEWAY_API_KEY=" + cliKey +
		"\nexport AGY_LLM_GATEWAY_WIRE_PROTOCOL=genai\nexport AGY_LLM_GATEWAY_MODELS=gemini-3.8-flash\\,gemini-4-carbon\n"
	const fish = "# UseGoodAI Antigravity CLI\nset -gx AGY_LLM_GATEWAY_URL " + connect.BaseURL +
		"\nset -gx AGY_LLM_GATEWAY_API_KEY " + cliKey +
		"\nset -gx AGY_LLM_GATEWAY_WIRE_PROTOCOL genai\nset -gx AGY_LLM_GATEWAY_MODELS gemini-3.8-flash,gemini-4-carbon\n"
	for _, tc := range []struct{ name, profile, env, fish, want string }{
		{"app", app, "", "", appKey},
		{"Bash or Zsh", "", bash, "", cliKey},
		{"fish", "", "", fish, cliKey},
		{"both shells", "", bash, fish, cliKey},
		{"app first", app, bash, fish, appKey},
		{"path only", "", "", "# UseGoodAI CLI PATH (no gateway settings)\nfish_add_path --path \"$HOME/.local/bin\"\n", ""},
		{"foreign URL", "", strings.Replace(bash, connect.BaseURL, "https://other.invalid", 1), "", ""},
		{"marker missing", "", strings.TrimPrefix(bash, "# UseGoodAI Antigravity CLI\n"), "", ""},
		{"foreign protocol", "", "", strings.Replace(fish, "genai", "other", 1), ""},
		{"nonliteral", "", strings.Replace(bash, cliKey, "$(never-run)", 1), "", ""},
		{"bad profile", `{"key":"short"}`, "", "", ""},
		{"bad models", `{"key":"` + appKey + `","models":["wrong"]}`, "", "", ""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			home := t.TempDir()
			g := gateway{home: home, path: filepath.Join(home, "probe.sh"), service: &connect.Service{BaseURL: connect.BaseURL}}
			for path, data := range map[string]string{
				"Library/Application Support/UseGoodAI/Antigravity/connection.json": tc.profile,
				"Library/Application Support/UseGoodAI/Antigravity/cli.env":         tc.env,
				".config/fish/conf.d/usegoodai-antigravity-cli.fish":                tc.fish,
				".local/bin/agy": "fixture",
				"probe.sh":       "echo '已保存 UseGoodAI'\n",
			} {
				if data == "" {
					continue
				}
				dst := filepath.Join(home, path)
				if err := os.MkdirAll(filepath.Dir(dst), 0700); err != nil {
					t.Fatal(err)
				}
				if err := os.WriteFile(dst, []byte(data), 0600); err != nil {
					t.Fatal(err)
				}
			}
			if g.LocalKey() != tc.want {
				t.Fatal("wrong legacy credential selection")
			}
			if g.Status().State == connect.StateUseGoodAI {
				t.Fatal("old file treated as an effective native config")
			}
			if runtime.GOOS != "windows" && tc.want != "" {
				if r := g.Connect(context.Background(), tc.want, "", ""); r.Imported {
					t.Fatal("old file accepted as readback")
				}
			}
		})
	}
}

func TestCatalogUsesNoninteractiveScript(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("POSIX script adapter")
	}
	home := t.TempDir()
	path := filepath.Join(home, "catalog.sh")
	if err := os.WriteFile(path, []byte(`set -e
test "$1" = --codex-home
test "$2" = "$HOME/.codex"
test "$CODEX_HOME" = "$2"
if read -r line; then exit 2; fi
test "$#" = 2`), 0700); err != nil {
		t.Fatal(err)
	}
	c := catalog{path}
	if !c.Available() {
		t.Fatal("catalog missing")
	}
	if _, err := c.Run(context.Background(), filepath.Join(home, ".codex"), false); err != nil {
		t.Fatal(err)
	}
	if _, err := c.Run(context.Background(), filepath.Join(home, ".codex"), true); err == nil {
		t.Fatal("nonzero exit ignored")
	}
}
