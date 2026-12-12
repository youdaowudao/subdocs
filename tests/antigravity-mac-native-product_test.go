//go:build darwin

package connect

// Actual Mac candidate command/normal-entry integration using a synthetic local gateway.
// The actual App and CLI must read the same synthetic per-user file;
// Competing URL and key fixtures must never appear in an actual client request.
import (
	"context"
	"encoding/json"

	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"reflect"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"
	"unicode/utf8"
)

func TestAntigravityMacNativeProduct(t *testing.T) {
	if os.Getenv("GITHUB_ACTIONS") != "true" || os.Getenv("AGY_MAC_NATIVE_PRODUCT") != "1" {
		t.Skip("disposable macOS session only")
	}
	app, cli, ev := os.Getenv("AGY_TEST_APP"), os.Getenv("AGY_TEST_CLI"), os.Getenv("AGY_TEST_EVIDENCE")
	if app == "" || cli == "" || ev == "" {
		t.Fatal("missing fixture")
	}
	if err := os.MkdirAll(ev, 0700); err != nil {
		t.Fatal(err)
	}
	uid, err := exec.Command("id", "-u").Output()
	if err != nil {
		t.Fatal(err)
	}
	console, err := exec.Command("stat", "-f", "%u", "/dev/console").Output()
	if err != nil {
		t.Fatal(err)
	}
	if strings.TrimSpace(string(uid)) != strings.TrimSpace(string(console)) {
		t.Fatal("runner is not the current graphical account")
	}
	manager, _ := exec.Command("launchctl", "managername").Output()
	t.Logf("current user matches console, manager %s", strings.TrimSpace(string(manager)))
	for _, p := range []string{filepath.Join(os.Getenv("HOME"), ".antigravity", "settings.json"), "/Library/Application Support/Antigravity/admin_settings.json"} {
		if _, err := os.Lstat(p); !os.IsNotExist(err) {
			t.Fatalf("refusing existing gateway configuration %s", p)
		}
	}
	const key = "sk-synthetic-mac-native-file"
	const rotatedKey = "synthetic_mac_native_rotated"
	var noModels atomic.Bool
	token := fmt.Sprint(time.Now().UnixNano() % 100000000)
	var mu sync.Mutex
	var requests []string
	var seen = map[string]string{}
	gateway := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		label := ""
		if r.Header.Get("Authorization") == "Bearer "+key {
			label = "first"
		}
		if r.Header.Get("Authorization") == "Bearer "+rotatedKey {
			label = "rotated"
		}
		ok := label != ""
		mu.Lock()
		requests = append(requests, fmt.Sprintf("%s %s fixture=%s", r.Method, r.URL.Path, label))
		mu.Unlock()
		if strings.HasPrefix(r.URL.Path, "/environment") || strings.HasPrefix(r.URL.Path, "/legacy-file") || strings.HasPrefix(r.URL.Path, "/shell") {
			t.Error("client followed a stale endpoint", r.URL.Path)
			w.WriteHeader(400)
			return
		}
		if !ok {
			w.WriteHeader(401)
			return
		}
		if r.Method == "GET" && r.URL.Path == "/v1beta/models" {
			if noModels.Load() {
				w.WriteHeader(http.StatusServiceUnavailable)
				return
			}
			_ = json.NewEncoder(w).Encode(map[string]any{"models": []map[string]string{{"name": "models/gemini-3.8-flash"}}})
			return
		}
		if strings.HasPrefix(r.URL.Path, "/v1beta:") {
			_, _ = w.Write([]byte("{}"))
			return
		}
		if r.Method != "POST" || r.URL.Path != "/v1beta/models/gemini-3.8-flash:streamGenerateContent" {
			w.WriteHeader(404)
			return
		}
		var b map[string]json.RawMessage
		if json.NewDecoder(r.Body).Decode(&b) != nil || b["contents"] == nil || b["tools"] == nil {
			w.WriteHeader(400)
			return
		}
		fixture := ""
		for _, name := range []string{"app1", "app2", "cli", "rotated", "app-rotated"} {
			if strings.Contains(string(b["contents"]), "test-"+name+"-"+token) {
				fixture = name
			}
		}
		if fixture == "" {
			w.WriteHeader(400)
			return
		}
		mu.Lock()
		seen[fixture] = label
		requests = append(requests, "native prompt matched "+fixture)
		mu.Unlock()
		reply := "UseGoodAI reply " + fixture + " " + token
		w.Header().Set("Content-Type", "text/event-stream")
		fmt.Fprintf(w, "data: {\"candidates\":[{\"index\":0,\"content\":{\"role\":\"model\",\"parts\":[{\"text\":%q}]},\"finishReason\":\"STOP\"}],\"usageMetadata\":{\"promptTokenCount\":12,\"candidatesTokenCount\":8,\"totalTokenCount\":20}}\n\n", reply)
	}))
	defer gateway.Close()
	defer func() {
		mu.Lock()
		defer mu.Unlock()
		_ = os.WriteFile(filepath.Join(ev, "requests.txt"), []byte(strings.Join(requests, "\n")+"\n"), 0600)
	}()
	dir := t.TempDir()
	// The only candidate input is the newly identified shared per-user
	// configuration. Refuse a real preexisting file on the disposable VM.
	for _, name := range []string{"AGY_LLM_GATEWAY_URL", "AGY_LLM_GATEWAY_API_KEY", "AGY_LLM_GATEWAY_WIRE_PROTOCOL", "AGY_LLM_GATEWAY_MODELS", "AGY_LLM_GATEWAY_CA_CERT"} {
		out, _ := exec.Command("launchctl", "getenv", name).Output()
		if strings.TrimSpace(string(out)) != "" || os.Getenv(name) != "" {
			t.Fatal("unexpected inherited gateway configuration: " + name)
		}
	}
	user := filepath.Join(os.Getenv("HOME"), ".gemini", "config", "config.json")
	if _, err := os.Lstat(user); !os.IsNotExist(err) {
		t.Fatal("refusing existing shared user file")
	}
	if err := os.MkdirAll(filepath.Dir(user), 0700); err != nil {
		t.Fatal(err)
	}
	baseline := map[string]any{"userSettings": map[string]any{"enableAdc": false}, "plugins": map[string]any{}, "useGoodAISyntheticProbe": "retain-this-unrelated-field"}
	baselineBytes, _ := json.MarshalIndent(baseline, "", "  ")
	if err := os.WriteFile(user, baselineBytes, 0600); err != nil {
		t.Fatal(err)
	}
	profile := filepath.Join(os.Getenv("HOME"), "Library/Application Support/UseGoodAI/Antigravity")
	if _, err := os.Lstat(profile); !os.IsNotExist(err) {
		t.Fatal("existing assistant profile")
	}
	defer os.Remove(user)
	// The bundled script is the same as the published script, with only the
	// fixed endpoint changed to the disposable local mock in this fixture.
	actual := os.Getenv("AGY_TEST_ASSISTANT")
	if actual == "" {
		t.Fatal("missing built assistant")
	}
	source := filepath.Join(filepath.Dir(actual), "..", "Resources", "antigravity.sh")
	scriptBytes, err := os.ReadFile(source)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Count(string(scriptBytes), `BASE_URL="https://api.usegoodai.com"`) != 1 {
		t.Fatal("unexpected endpoint declaration")
	}
	scriptBytes = []byte(strings.Replace(string(scriptBytes), `BASE_URL="https://api.usegoodai.com"`, `BASE_URL="`+gateway.URL+`"`, 1))
	if err = os.WriteFile(source, scriptBytes, 0600); err != nil {
		t.Fatal(err)
	}
	// Sign the separate test fixture after changing only the mock endpoint.
	if o, e := exec.Command("codesign", "--force", "--deep", "--sign", "-", filepath.Clean(filepath.Join(filepath.Dir(actual), "..", ".."))).CombinedOutput(); e != nil {
		t.Fatalf("fixture signing: %v %s", e, o)
	}
	// Test the real executable's command bridge as well as the direct Shell.
	invoke := func(bridge bool, k string, action string, want bool, extraEnv ...string) string {
		t.Helper()
		var cmd *exec.Cmd
		if bridge {
			cmd = exec.Command(actual, "--antigravity", action)
		} else {
			cmd = exec.Command("/bin/bash", source, action)
			if action == "connect" {
				cmd.Args = append(cmd.Args, "--from-assistant")
			}
		}
		cmd.Stdin = strings.NewReader(k + "\n")
		cmd.Env = append(os.Environ(), extraEnv...)
		out, err := cmd.CombinedOutput()
		for _, secret := range []string{key, rotatedKey, "synthetic_session_no_use", "synthetic_shell_no_use"} {
			if strings.Contains(string(out), secret) {
				t.Fatal("disclosed credential in command output")
			}
		}
		t.Logf("candidate command %s bridge=%v: %s", action, bridge, out)
		if (err == nil) != want {
			t.Fatalf("unexpected candidate command result: %v", err)
		}
		// Real Bash 3.2 must retain the error code/field name and
		// complete UTF-8 message, not merely exit nonzero.
		if !utf8.Valid(out) {
			t.Fatal("invalid UTF-8 in candidate command output")
		}
		if k == "sk-synthetic-rejected" && !strings.Contains(string(out), "HTTP 401") {
			t.Fatal("missing HTTP rejection code")
		}
		return string(out)
	}
	// An incomplete input cannot be installed. A complete key still installs
	// when the service rejects it; the refusal must appear as a warning.
	invoke(true, "short", "connect", false)
	if out, _ := os.ReadFile(user); string(out) != string(baselineBytes) {
		t.Fatal("short input overwrote baseline")
	}
	invoke(true, "sk-synthetic-rejected", "connect", true)
	if out, _ := os.ReadFile(user); !strings.Contains(string(out), "sk-synthetic-rejected") {
		t.Fatal("refusal prevented local configuration")
	}
	invoke(true, "", "restore", true)
	if err := os.WriteFile(user, baselineBytes, 0600); err != nil {
		t.Fatal(err)
	}
	invoke(false, key, "connect", true, "AGY_LLM_GATEWAY_URL=http://127.0.0.1:1")
	invoke(true, "", "restore", true)
	// Reconnect after a partial external edit. Recovery must never pair a
	// previously imported synthetic API key with the edited URL.
	for _, broken := range []bool{false, true} {
		prior := map[string]any{"enabled": true, "url": "https://initial.invalid", "apiKey": "prior_synthetic_value", "wireProtocol": "genai"}
		initial, _ := json.Marshal(map[string]any{"gateway": prior})
		if err := os.WriteFile(user, initial, 0600); err != nil {
			t.Fatal(err)
		}
		invoke(true, key, "connect", true)
		buf, err := os.ReadFile(user)
		if err != nil {
			t.Fatal(err)
		}
		var changed map[string]any
		if json.Unmarshal(buf, &changed) != nil {
			t.Fatal("bad configuration")
		}
		changed["gateway"].(map[string]any)["url"] = "https://changed.invalid"
		buf, _ = json.Marshal(changed)
		if err := os.WriteFile(user, buf, 0600); err != nil {
			t.Fatal(err)
		}
		invoke(true, "", "restore", false)
		if broken {
			if err := os.WriteFile(filepath.Join(profile, "native.json"), []byte("{"), 0600); err != nil {
				t.Fatal(err)
			}
		}
		invoke(true, rotatedKey, "connect", true)
		invoke(true, "", "restore", true)
		raw, err := os.ReadFile(user)
		if err != nil {
			t.Fatal(err)
		}
		var final map[string]any
		if json.Unmarshal(raw, &final) != nil || broken && final["gateway"] != nil || !broken && !reflect.DeepEqual(final["gateway"], prior) {
			t.Fatal("restoration target did not match initial state", broken)
		}
	}
	if err := os.WriteFile(user, baselineBytes, 0600); err != nil {
		t.Fatal(err)
	}
	// Existing old managed files must be migrated, not retained as duplicate keys.
	if err := os.MkdirAll(profile, 0700); err != nil {
		t.Fatal(err)
	}
	oldProfile := filepath.Join(profile, "connection.json")
	oldData, _ := json.Marshal(map[string]any{"key": key, "models": []string{"gemini-3.8-flash"}, "appPath": app + "/Contents/MacOS/Antigravity"})
	if err := os.WriteFile(oldProfile, oldData, 0600); err != nil {
		t.Fatal(err)
	}
	legacy := filepath.Join(profile, "cli.env")
	if err := os.WriteFile(legacy, []byte("# UseGoodAI Antigravity CLI\nexport AGY_LLM_GATEWAY_URL="+gateway.URL+"\nexport AGY_LLM_GATEWAY_API_KEY="+key+"\nexport AGY_LLM_GATEWAY_WIRE_PROTOCOL=genai\nexport AGY_LLM_GATEWAY_MODELS=gemini-3.8-flash\n"), 0600); err != nil {
		t.Fatal(err)
	}
	calls := 0
	writeConfig := func(k string) {
		if k == "" {
			notice := invoke(true, "", "restore", true)
			if !strings.Contains(notice, "临时网关变量未恢复") || !strings.Contains(notice, profile) {
				t.Fatal("restore did not identify the displaced session settings")
			}
			return
		}
		calls++
		invoke(calls == 1, k, "connect", true)
		invoke(calls != 1, "", "status", true)
		for _, p := range []string{oldProfile, legacy} {
			if _, err := os.Lstat(p); !os.IsNotExist(err) {
				t.Fatal("legacy credential copy retained")
			}
		}
		meta, err := os.ReadFile(filepath.Join(profile, "native.json"))
		if err != nil || strings.Contains(string(meta), key) || strings.Contains(string(meta), rotatedKey) {
			t.Fatal("metadata leaked key or missing")
		}
	}
	// Keep the same synthetic server but identify the source of the chosen
	// URL from its path. Do not change an existing launchd binding or file.
	legacySettings := filepath.Join(os.Getenv("HOME"), ".antigravity", "settings.json")
	if err := os.MkdirAll(filepath.Dir(legacySettings), 0700); err != nil {
		t.Fatal(err)
	}
	legacyJSON, _ := json.Marshal(map[string]any{"gateway": map[string]any{"enabled": true, "wireProtocol": "genai", "apiKey": "synthetic_legacy_no_use", "url": gateway.URL + "/legacy-file"}})
	if err := os.WriteFile(legacySettings, legacyJSON, 0600); err != nil {
		t.Fatal(err)
	}
	defer os.Remove(legacySettings)
	if err := exec.Command("launchctl", "setenv", "AGY_LLM_GATEWAY_URL", gateway.URL+"/environment").Run(); err != nil {
		t.Fatal(err)
	}
	defer exec.Command("launchctl", "unsetenv", "AGY_LLM_GATEWAY_URL").Run()
	rc := filepath.Join(os.Getenv("HOME"), ".zshrc")
	priorRC, rcErr := os.ReadFile(rc)
	if rcErr != nil && !os.IsNotExist(rcErr) {
		t.Fatal(rcErr)
	}
	if rcErr == nil {
		info, err := os.Lstat(rc)
		if err != nil || !info.Mode().IsRegular() || strings.Contains(string(priorRC), "AGY_LLM_GATEWAY_") {
			t.Fatal("refusing existing Zsh setup")
		}
		defer os.WriteFile(rc, priorRC, info.Mode().Perm())
	} else {
		defer os.Remove(rc)
	}
	block := "\n# unrelated marker\nif true; then\n  export AGY_LLM_GATEWAY_URL='" + gateway.URL + "/shell'\n  export AGY_LLM_GATEWAY_API_KEY=synthetic_shell_no_use\nfi\n"
	rcFixture := string(priorRC) + block
	if err := os.WriteFile(rc, []byte(rcFixture), 0600); err != nil {
		t.Fatal(err)
	}
	// Exercise a failure clearing the second session variable independently
	// of the signed assistant. Only this one command is fault-injected. The
	// next run must use the unmodified launcher and retain the first snapshot.
	const sessionKey = "synthetic_session_no_use"
	if err := exec.Command("launchctl", "setenv", "AGY_LLM_GATEWAY_API_KEY", sessionKey).Run(); err != nil {
		t.Fatal(err)
	}
	defer exec.Command("launchctl", "unsetenv", "AGY_LLM_GATEWAY_API_KEY").Run()
	fault := strings.Replace(string(scriptBytes), `if ! /bin/launchctl unsetenv "$n" ||`, `if [[ "$n" = AGY_LLM_GATEWAY_API_KEY ]] || ! /bin/launchctl unsetenv "$n" ||`, 1)
	if fault == string(scriptBytes) {
		t.Fatal("missing fault-injection site")
	}
	originalConfig, _ := os.ReadFile(user)
	failed := exec.Command("/bin/bash", "-s", "--", "connect")
	failed.Env = append(os.Environ(), "USEGOODAI_KEY="+key)
	failed.Stdin = strings.NewReader(fault)
	output, failure := failed.CombinedOutput()
	if failure == nil || !strings.Contains(string(output), "请重新启动 Mac") || strings.Contains(string(output), sessionKey) || strings.Contains(string(output), key) {
		t.Fatal("incomplete environment clear not reported safely")
	}
	if got, e := os.ReadFile(user); e != nil || string(got) != string(originalConfig) {
		t.Fatal("user file not rolled back after interrupted clear")
	}
	if got, e := os.ReadFile(rc); e != nil || string(got) != rcFixture {
		t.Fatal("shell file not rolled back after interrupted clear")
	}
	if v, _ := exec.Command("launchctl", "getenv", "AGY_LLM_GATEWAY_URL").Output(); len(strings.TrimSpace(string(v))) != 0 {
		t.Fatal("expected partial clear")
	}
	if v, _ := exec.Command("launchctl", "getenv", "AGY_LLM_GATEWAY_API_KEY").Output(); strings.TrimSpace(string(v)) != sessionKey {
		t.Fatal("second variable not retained for retry")
	}
	snapshots, e := filepath.Glob(filepath.Join(profile, "session.backup.*"))
	if e != nil || len(snapshots) != 1 {
		t.Fatal("missing original session backup")
	}
	beforeRetry, e := os.ReadFile(snapshots[0])
	if e != nil || !strings.Contains(string(beforeRetry), sessionKey) || !strings.Contains(string(beforeRetry), gateway.URL+"/environment") {
		t.Fatal("incomplete original session backup")
	}
	discover := os.Getenv("AUTO_CONNECT_DISCOVERY_TEST") == "1"
	noModels.Store(discover)
	writeConfig(key)
	noModels.Store(false)
	if v, _ := exec.Command("launchctl", "getenv", "AGY_LLM_GATEWAY_URL").Output(); len(strings.TrimSpace(string(v))) != 0 {
		t.Fatal("user graphical override remained")
	}
	if v, _ := exec.Command("launchctl", "getenv", "AGY_LLM_GATEWAY_API_KEY").Output(); len(strings.TrimSpace(string(v))) != 0 {
		t.Fatal("stale session key remained")
	}
	backups, e := filepath.Glob(filepath.Join(profile, "session.backup.*"))
	if e != nil || len(backups) != 2 {
		t.Fatal("retry did not make a separate session snapshot")
	}
	for _, p := range backups {
		if stat, e := os.Stat(p); e != nil || stat.Mode().Perm() != 0600 {
			t.Fatal("session backup is not private")
		}
	}
	if afterRetry, e := os.ReadFile(snapshots[0]); e != nil || string(afterRetry) != string(beforeRetry) {
		t.Fatal("retry replaced the original snapshot")
	}
	t.Log("PASS interrupted session clear: explicit warning, file rollback, private first snapshot retained and retry successful")
	if buf, e := os.ReadFile(rc); e != nil || !strings.Contains(string(buf), "# unrelated marker") || strings.Count(string(buf), "# UseGoodAI paused: ") != 2 {
		t.Fatal("shell override not scoped to gateway settings")
	} else {
		// Check only our fixture. Never execute any of the user's rc.
		paused := strings.TrimPrefix(string(buf), string(priorRC))
		for _, shell := range []string{"/bin/bash", "/bin/zsh"} {
			check := exec.Command(shell, "-fn")
			check.Stdin = strings.NewReader(paused)
			if err := check.Run(); err != nil {
				t.Fatal("pausing the only command in a branch broke", shell)
			}
		}
	}
	t.Log("Candidate wrote 0600 shared native configuration; no gateway environment or machine policy")
	inspectConfig := func(label, expected string) {
		info, err := os.Stat(user)
		if err != nil {
			t.Fatal(err)
		}
		data, err := os.ReadFile(user)
		if err != nil {
			t.Fatal(err)
		}
		var current map[string]any
		if json.Unmarshal(data, &current) != nil {
			t.Fatal("native file became invalid")
		}
		g, ok := current["gateway"].(map[string]any)
		matched := ok && g["apiKey"] == expected && g["url"] == gateway.URL && g["wireProtocol"] == "genai"
		otherUID, otherErr := exec.Command("sudo", "-u", "nobody", "id", "-u").Output()
		otherVerified := otherErr == nil && strings.TrimSpace(string(otherUID)) != strings.TrimSpace(string(uid))
		checked := map[string]any{"privateMode": info.Mode().Perm() == 0600, "gatewayMatched": matched, "unrelatedMarkerRetained": current["useGoodAISyntheticProbe"] == "retain-this-unrelated-field", "otherIdentityVerified": otherVerified, "otherOrdinaryIdentityCannotRead": otherVerified && exec.Command("sudo", "-u", "nobody", "test", "-r", user).Run() != nil}
		encoded, _ := json.MarshalIndent(checked, "", "  ")
		_ = os.WriteFile(filepath.Join(ev, label+"-config-readback.json"), encoded, 0600)
		if info.Mode().Perm() != 0600 || !matched || current["useGoodAISyntheticProbe"] != baseline["useGoodAISyntheticProbe"] {
			t.Error("native App or CLI changed credential file protection/data", label)
		}
	}
	// Only the tool's initial write must keep the original unrelated data
	// unchanged. The official clients may legitimately update their own
	// userSettings or plugins after they run.
	inspectConfig("initial", key)
	originalData, _ := os.ReadFile(user)
	var firstReadback map[string]any
	if json.Unmarshal(originalData, &firstReadback) != nil || !reflect.DeepEqual(firstReadback["userSettings"], baseline["userSettings"]) || !reflect.DeepEqual(firstReadback["plugins"], baseline["plugins"]) {
		t.Fatal("candidate modified unrelated initial settings")
	}

	m, _ := firstReadback["models"].(map[string]any)
	if discover {
		if m["defaultModelId"] != nil || m["list"] != nil {
			t.Fatal("failed lookup left stale models")
		}
		t.Log("503 on import; signed command wrote no list or default before opening App and CLI")
	} else if m["defaultModelId"] != "gemini-3.8-flash" || m["list"] == nil {
		t.Fatal("successful model list not installed")
	}
	apple := func(script string) ([]byte, error) {
		ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
		defer cancel()
		return exec.CommandContext(ctx, "osascript", "-e", script).CombinedOutput()
	}
	shot := func(name string) {
		if err := exec.Command("/usr/sbin/screencapture", "-x", filepath.Join(ev, name+".png")).Run(); err != nil {
			t.Error("actual screen capture", name, err)
		}
	}
	waitSeen := func(name string, expected string, timeout time.Duration) bool {
		until := time.Now().Add(timeout)
		for time.Now().Before(until) {
			mu.Lock()
			b := seen[name] == expected
			mu.Unlock()
			if b {
				return true
			}
			time.Sleep(time.Second)
		}
		return false
	}
	quitApp := func() {
		if exec.Command("pgrep", "-x", "Antigravity").Run() != nil {
			return
		}
		_, _ = apple(`tell application "Antigravity" to quit`)
		for i := 0; i < 15; i++ {
			if exec.Command("pgrep", "-x", "Antigravity").Run() != nil {
				return
			}
			time.Sleep(time.Second)
		}
	}
	if exec.Command("pgrep", "-x", "Antigravity").Run() == nil {
		t.Fatal("refusing existing App process")
	}
	defer quitApp()
	for i := 1; i <= 2; i++ {
		name := fmt.Sprintf("app%d", i)
		if i == 1 {
			if err := exec.Command("open", "-a", app).Run(); err != nil {
				t.Error(err)
				break
			}
		} else {
			if out, err := apple(fmt.Sprintf(`tell application "Finder" to open (POSIX file %q as alias)`, app)); err != nil {
				t.Errorf("Finder normal open not verified: %v %s", err, out)
				break
			}
		}
		time.Sleep(25 * time.Second)
		out, err := apple(`tell application "System Events" to tell process "Antigravity" to set frontmost to true`)
		if err != nil {
			t.Errorf("normal UI unavailable: %v %s", err, out)
			shot(name + "-unavailable")
			break
		}
		front, err := apple(`tell application "System Events" to get name of first application process whose frontmost is true`)
		if err != nil || strings.TrimSpace(string(front)) != "Antigravity" {
			t.Error("actual App not foreground")
			shot(name + "-unavailable")
			break
		}
		shot(name + "-before")
		out, err = apple(fmt.Sprintf("tell application \"System Events\"\n tell process \"Antigravity\"\n keystroke %q\n key code 36\n end tell\nend tell", "test-"+name+"-"+token))
		if err != nil {
			t.Errorf("normal GUI input unavailable: %v %s", err, out)
			break
		}
		if !waitSeen(name, "first", 50*time.Second) {
			t.Error("no native request from normal entry", name)
			shot(name + "-no-reply")
			quitApp()
			break
		}
		time.Sleep(5 * time.Second)
		shot(name + "-reply")
		quitApp()
		if exec.Command("pgrep", "-x", "Antigravity").Run() == nil {
			t.Error("App did not normally quit")
			break
		}
		inspectConfig(name, key)
		t.Log("native request through normal App entry " + name)
	}
	// Start Terminal after the session configuration, without injecting gateway
	// variables into the command or altering shell start files.
	if exec.Command("pgrep", "-x", "Terminal").Run() == nil {
		t.Error("preexisting Terminal prevents independent new-process verification")
		return
	}
	terminalOut := filepath.Join(ev, "cli-output.txt")
	terminalCode := filepath.Join(ev, "cli-code.txt")
	quote := func(v string) string { return "'" + strings.ReplaceAll(v, "'", "'\\''") + "'" }
	// Opening a normal executable .command document starts Terminal via
	// LaunchServices, not via AppleEvents automation of Terminal. No gateway
	// values are passed to this shell. It is a disposable test artifact.
	script := filepath.Join(dir, "mac-session-cli.command")
	contents := "#!/bin/zsh -l\n" + quote(cli) + " --print-timeout 30s -p " + quote("test-cli-"+token) + " >" + quote(terminalOut) + " 2>&1\n" +
		"result=$?\ncat " + quote(terminalOut) + "\nprintf '%s\\n' \"$result\" >" + quote(terminalCode) + "\n"
	if err := os.WriteFile(script, []byte(contents), 0700); err != nil {
		t.Fatal(err)
	}
	if err := exec.Command("open", "-a", "Terminal", script).Run(); err != nil {
		t.Errorf("normal Terminal document open: %v", err)
		shot("cli-unavailable")
		return
	}

	for i := 0; i < 55; i++ {
		if _, err := os.Stat(terminalCode); err == nil {
			break
		}
		time.Sleep(time.Second)
	}
	data, _ := os.ReadFile(terminalOut)
	code, _ := os.ReadFile(terminalCode)
	if strings.TrimSpace(string(code)) != "0" || !strings.Contains(string(data), "UseGoodAI reply cli "+token) || !waitSeen("cli", "first", time.Second) {
		t.Error("new Terminal CLI did not prove native reply")
		shot("cli-unverified")
	} else {
		inspectConfig("cli", key)
		t.Log("new normal Terminal CLI request and reply passed")
		front, err := apple(`tell application "System Events" to get name of first application process whose frontmost is true`)
		if err != nil || strings.TrimSpace(string(front)) != "Terminal" {
			t.Error("Terminal reply foreground not verified")
		}
		shot("cli-reply")
	}
	// The actual CLI has completed, but the terminal/session or a helper
	// can still be shutting down. Recheck all names used by the product,
	// close the visible Terminal normally, and record any lingering process
	// without printing its command line or environment.
	if front, _ := apple(`tell application "System Events" to get name of first application process whose frontmost is true`); strings.TrimSpace(string(front)) == "Terminal" {
		_, _ = apple(`tell application "System Events" to keystroke "q" using command down`)
	}
	waitClients := func() {
		t.Helper()
		for i := 0; i < 35; i++ {
			remaining := false
			for _, name := range []string{"Antigravity", "antigravity", "agy"} {
				if exec.Command("pgrep", "-x", name).Run() == nil {
					remaining = true
				}
			}
			if !remaining {
				return
			}
			time.Sleep(time.Second)
		}
		for _, name := range []string{"Antigravity", "antigravity", "agy"} {
			pids, _ := exec.Command("pgrep", "-x", name).Output()
			for _, pid := range strings.Fields(string(pids)) {
				details, _ := exec.Command("ps", "-p", pid, "-o", "pid=,ppid=,stat=,comm=").Output()
				t.Logf("still-running %s %s", name, strings.TrimSpace(string(details)))
			}
		}
		t.Fatal("client processes did not normally exit; leave product safety guard enabled")
	}
	waitClients()
	// The new process must observe a replacement key from the same file,
	// without environment refresh or a dedicated App launcher.
	writeConfig(rotatedKey)
	rotated, _ := os.ReadFile(user)
	var fresh map[string]any
	if json.Unmarshal(rotated, &fresh) != nil {
		t.Fatal("new key invalid configuration")
	}
	freshModels, _ := fresh["models"].(map[string]any)
	if freshModels["defaultModelId"] != "gemini-3.8-flash" || freshModels["list"] == nil {
		t.Fatal("normal model path unproven")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, cli, "--print-timeout", "30s", "-p", "test-rotated-"+token)
	cmd.Dir = dir
	out, err := cmd.CombinedOutput()
	_ = os.WriteFile(filepath.Join(ev, "cli-rotated.txt"), []byte(strings.ReplaceAll(strings.ReplaceAll(string(out), key, "[synthetic]"), rotatedKey, "[synthetic]")), 0600)
	if err != nil || !strings.Contains(string(out), "UseGoodAI reply rotated "+token) || !waitSeen("rotated", "rotated", time.Second) {
		t.Error("rotated CLI native file not verified", err)
	} else {
		t.Log("Rotated key read by new CLI from native file")
	}
	inspectConfig("rotated-cli", rotatedKey)
	// Reopen the actual App after changing only the per-user file.
	if err := exec.Command("open", "-a", app).Run(); err != nil {
		t.Error("rotated App open", err)
	} else {
		time.Sleep(25 * time.Second)
		if _, err := apple(`tell application "System Events" to tell process "Antigravity" to set frontmost to true`); err != nil {
			t.Error("rotated App foreground", err)
		} else {
			front, _ := apple(`tell application "System Events" to get name of first application process whose frontmost is true`)
			if strings.TrimSpace(string(front)) != "Antigravity" {
				t.Error("rotated App not foreground")
			} else {
				shot("app-rotated-before")
				_, err := apple(fmt.Sprintf("tell application \"System Events\"\n tell process \"Antigravity\"\n keystroke %q\n key code 36\n end tell\nend tell", "test-app-rotated-"+token))
				if err != nil || !waitSeen("app-rotated", "rotated", 50*time.Second) {
					t.Error("rotated native App did not reply", err)
					shot("app-rotated-unverified")
				} else {
					time.Sleep(5 * time.Second)
					shot("app-rotated-reply")
					t.Log("rotated original App entry matched")
				}
			}
		}
		quitApp()
	}
	waitClients()
	// Demonstrate native gateway detachment, not Google sign-in. Preserve
	// unrelated keys and do not send a real sign-in or a real service request.
	writeConfig("")
	for _, n := range []string{"AGY_LLM_GATEWAY_URL", "AGY_LLM_GATEWAY_API_KEY"} {
		if v, _ := exec.Command("launchctl", "getenv", n).Output(); len(strings.TrimSpace(string(v))) != 0 {
			t.Fatal("restored transient environment without user action")
		}
	}
	if buf, e := os.ReadFile(rc); e != nil || string(buf) != rcFixture {
		t.Fatal("initial shell configuration was not restored")
	}
	if rcErr == nil {
		if e := os.WriteFile(rc, priorRC, 0600); e != nil {
			t.Fatal(e)
		}
	} else if e := os.Remove(rc); e != nil {
		t.Fatal(e)
	}
	if e := os.Remove(legacySettings); e != nil {
		t.Fatal(e)
	}
	data, err = os.ReadFile(user)
	if err != nil {
		t.Fatal(err)
	}
	var restored map[string]any
	if json.Unmarshal(data, &restored) != nil {
		t.Fatal("invalid restored file")
	}
	restoredModels, _ := restored["models"].(map[string]any)
	if restored["gateway"] != nil || restoredModels["defaultModelId"] != nil || restoredModels["list"] != nil || restored["useGoodAISyntheticProbe"] != "retain-this-unrelated-field" {
		t.Fatal("fixture restore readback")
	}
	_ = os.WriteFile(filepath.Join(ev, "restored-file-check.txt"), []byte("Gateway and model fields absent; unrelated synthetic settings retained.\n"), 0600)
	t.Log("Native file restore readback succeeded.")
	mu.Lock()
	before := len(requests)
	mu.Unlock()
	if err := exec.Command("open", "-a", app).Run(); err != nil {
		t.Error("restore App reopen", err)
	} else {
		time.Sleep(20 * time.Second)
		shot("restored-app")
		mu.Lock()
		unchanged := len(requests) == before
		mu.Unlock()
		if !unchanged {
			t.Error("restored App contacted synthetic gateway")
		}
		quitApp()
	}
	waitClients()
	// The system v2 import must also verify the production URL and foreground
	// result. mac-exact-gateway.sh tests this against the unmodified signed ZIP.
	t.Log("Actual post-restore Google account sign-in and system relogin not tested.")
}
