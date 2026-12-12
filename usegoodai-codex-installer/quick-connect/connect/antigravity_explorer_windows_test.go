//go:build windows

package connect

// Diagnostic for the existing current-user registry path: no test-side
// gateway environment injection into clients. Only disposable Windows 10/11 x64
// runners, synthetic keys and local loopback-only mock requests.
import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

func TestAntigravityWindowsNormalEntry(t *testing.T) {
	cli, app, evidence := os.Getenv("AGY_TEST_CLI"), os.Getenv("AGY_TEST_APP"), os.Getenv("AGY_TEST_EVIDENCE")
	if os.Getenv("GITHUB_ACTIONS") != "true" || cli == "" || evidence == "" {
		t.Skip("explicit Windows desktop diagnostic")
	}
	for _, v := range os.Environ() {
		name, _, _ := strings.Cut(v, "=")
		if strings.HasPrefix(strings.ToUpper(name), "AGY_LLM_GATEWAY_") {
			t.Fatal("unexpected inherited gateway environment")
		}
	}
	store := newAntigravityEnvStore()
	previous, err := store.Read()
	if err != nil || len(previous) != 0 {
		t.Fatal("refusing existing gateway registry settings")
	}
	for _, path := range []string{filepath.Join(os.Getenv("USERPROFILE"), ".antigravity", "settings.json"), filepath.Join(os.Getenv("ProgramData"), "Antigravity", "admin_settings.json")} {
		if _, e := os.Lstat(path); !os.IsNotExist(e) {
			t.Fatal("refusing an existing or unreadable native policy")
		}
	}
	if err := os.MkdirAll(evidence, 0700); err != nil {
		t.Fatal(err)
	}
	var mu sync.Mutex
	var requests []string
	var expectedPrompt, expectedReply string
	var matchedPrompt bool
	discover := os.Getenv("AUTO_CONNECT_DISCOVERY_TEST") == "1"
	var unavailable bool
	const fake = "sk-fake-explorer-probe"
	expectedKey := fake
	const reply = "EXPLORER_NATIVE_GATEWAY_OK"
	s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		valid := r.Header.Get("Authorization") == "Bearer "+expectedKey
		refuse := unavailable
		requests = append(requests, fmt.Sprintf("%s %s bearer=%t", r.Method, r.URL.Path, valid))
		mu.Unlock()
		if !valid {
			w.WriteHeader(401)
			return
		}
		if r.Method == "GET" && r.URL.Path == "/v1beta/models" {
			if refuse {
				w.WriteHeader(503)
				return
			}
			_ = json.NewEncoder(w).Encode(map[string]any{"models": []map[string]string{{"name": "models/gemini-3.8-flash"}}})
			return
		}
		if strings.HasPrefix(r.URL.Path, "/v1beta:") {
			_, _ = w.Write([]byte("{}"))
			return
		}
		if r.URL.Path != "/v1beta/models/gemini-3.8-flash:streamGenerateContent" {
			w.WriteHeader(404)
			return
		}
		var body map[string]json.RawMessage
		if json.NewDecoder(r.Body).Decode(&body) != nil || body["contents"] == nil || body["tools"] == nil {
			w.WriteHeader(400)
			return
		}
		mu.Lock()
		response := reply
		if expectedPrompt != "" && strings.Contains(string(body["contents"]), expectedPrompt) {
			matchedPrompt = true
			response = expectedReply
			requests = append(requests, "actual App prompt matched unique marker, reply returned")
		}
		mu.Unlock()
		w.Header().Set("Content-Type", "text/event-stream")
		fmt.Fprintf(w, "data: {\"candidates\":[{\"index\":0,\"content\":{\"role\":\"model\",\"parts\":[{\"text\":%q}]},\"finishReason\":\"STOP\"}],\"usageMetadata\":{\"promptTokenCount\":12,\"candidatesTokenCount\":8,\"totalTokenCount\":20}}\n\n", response)
	}))
	defer s.Close()
	defer func() {
		mu.Lock()
		defer mu.Unlock()
		_ = os.WriteFile(filepath.Join(evidence, "registry-requests.txt"), []byte(strings.Join(requests, "\n")+"\n"), 0600)
	}()
	dir := t.TempDir()
	a := NewAntigravity(s.URL)
	a.Dir = filepath.Join(dir, "profile")
	a.Client = s.Client()
	defer func() {
		r := a.Restore()
		if r.Tone == ToneError {
			t.Error("actual restore failed", r.Message)
		}
		current, err := store.Read()
		if err != nil || len(current) != 0 {
			t.Error("current-user registry restore not verified")
			// Emergency cleanup of synthetic values on this disposable runner.
			if err == nil {
				_ = store.Write(current, previous)
			}
			if refresher, ok := store.(antigravityEnvRefresh); ok {
				_ = refresher.Refresh()
			}
		}
	}()
	mu.Lock()
	unavailable = discover
	mu.Unlock()
	connected := a.Connect(context.Background(), fake, "Actions normal-entry", "")
	mu.Lock()
	unavailable = false
	mu.Unlock()
	if !connected.Imported || (discover && !strings.Contains(connected.Message, "503")) {
		t.Fatal("model-list outage not reported or import failed", connected.Message)
	}
	if connected.Tone == ToneError || connected.Antigravity.State != StateUseGoodAI {
		t.Fatal("actual configuration failed", connected.Message)
	}
	if !connected.Antigravity.CLIDetected || (app != "" && !connected.Antigravity.AppDetected) {
		t.Fatal("the official App or CLI installation was not detected")
	}
	t.Log("Actual helper persistence:", connected.Tone, connected.Message)
	cfg := a.values(antigravityProfile{Key: fake, Models: []string{"gemini-3.8-flash"}})
	if discover {
		delete(cfg, antigravityVariables[3])
	}
	current, err := store.Read()
	if err != nil {
		t.Fatal(err)
	}
	for _, n := range antigravityVariables {
		if current[n] != cfg[n] {
			t.Fatal("registry readback mismatch", n)
		}
	}
	t.Log("Current-user registry readback passed")
	if discover {
		if current[antigravityVariables[3]].Present {
			t.Fatal("optional list present")
		}
		t.Log("Model lookup returned 503 during actual import; allowlist absent")
	}
	// A different lower-priority gateway must not replace either the URL
	// or key for the ordinary CLI or desktop entry.
	userFile := filepath.Join(os.Getenv("USERPROFILE"), ".antigravity", "settings.json")
	if err := os.MkdirAll(filepath.Dir(userFile), 0700); err != nil {
		t.Fatal(err)
	}
	settings, err := os.OpenFile(userFile, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if err != nil {
		t.Fatal(err)
	}
	defer os.Remove(userFile)
	_, err = settings.WriteString(`{"gateway":{"url":"http://127.0.0.1:1","apiKey":"fixture-old-gateway","wireProtocol":"genai"}}`)
	if closeErr := settings.Close(); err != nil || closeErr != nil {
		t.Fatal("write competing test settings")
	}
	probeAntigravityWindowsShells(t, filepath.Join(dir, "initial"), filepath.Join(evidence, "initial"), cli, s.URL, fake, reply, []string{"powershell", "cmd"})
	if app != "" {
		t.Run("desktop", func(t *testing.T) {
			quote := func(s string) string { return "'" + strings.ReplaceAll(s, "'", "''") + "'" }
			for pass := 1; pass <= 2; pass++ {
				// App launch, with no process-level environment injection. The test
				// does not count a process or an inaccessible GUI window as success.
				// Use distinct request and response markers. The Windows OCR
				// fallback confuses capital I with l and 0 with O on dark mode.
				nonce := time.Now().UnixNano()
				prompt := fmt.Sprintf("test-%08d", nonce%100000000)
				appReply := "Response " + strings.Map(func(r rune) rune { return r + 2 }, fmt.Sprintf("%08o", nonce&0xffffff))
				mu.Lock()
				expectedPrompt, expectedReply, matchedPrompt = prompt, appReply, false
				mu.Unlock()
				_ = exec.Command("powershell.exe", "-NoProfile", "-Command", "Get-Process Antigravity -ErrorAction SilentlyContinue | Stop-Process -ErrorAction SilentlyContinue").Run()
				defer exec.Command("powershell.exe", "-NoProfile", "-Command", "Get-Process Antigravity -ErrorAction SilentlyContinue | Stop-Process -ErrorAction SilentlyContinue").Run()
				if out, err := exec.Command("powershell.exe", "-NoProfile", "-Command", fmt.Sprintf(`$w=New-Object -ComObject WScript.Shell; $l=$w.CreateShortcut(%s); $l.TargetPath=%s; $l.Save(); Start-Process explorer.exe -ArgumentList ('"'+%s+'"')`, quote(filepath.Join(dir, "app.lnk")), quote(app), quote(filepath.Join(dir, "app.lnk")))).CombinedOutput(); err != nil {
					t.Errorf("Explorer App launch limitation: %v %s", err, out)
					return
				}
				cmd := exec.Command("powershell.exe", "-NoProfile", "-File", os.Getenv("AGY_TEST_INTERACT"))
				shot := filepath.Join(evidence, fmt.Sprintf("app-%d", pass))
				_ = os.MkdirAll(shot, 0700)
				cmd.Env = append(os.Environ(), "AGY_TEST_EVIDENCE="+shot, "AGY_TEST_PID=", "AGY_TEST_PROMPT="+prompt, "AGY_TEST_REPLY="+appReply)
				out, err := cmd.CombinedOutput()
				_ = os.WriteFile(filepath.Join(shot, "interaction.txt"), out, 0600)
				if err != nil {
					t.Errorf("actual App foreground interaction unavailable; unverified: %v", err)
					return
				}
				mu.Lock()
				ok := matchedPrompt
				expectedPrompt, expectedReply = "", ""
				mu.Unlock()
				if !ok {
					t.Error("actual App request not observed")
					return
				} else {
					t.Logf("App normal launch %d native request observed; evaluate screenshot and exact request evidence", pass)
				}
			}
		})
	}
	// A second explicit connection must replace the key for newly launched
	// terminals, not only change the registry on disk.
	const rotated = "sk-fake-explorer-rotated"
	mu.Lock()
	expectedKey = rotated
	mu.Unlock()
	r := a.Connect(context.Background(), rotated, "Actions rotation", "")
	if r.Tone == ToneError || r.Antigravity.State != StateUseGoodAI {
		t.Error("actual key rotation failed", r.Message)
	} else {
		probeAntigravityWindowsShells(t, filepath.Join(dir, "rotated"), filepath.Join(evidence, "rotated"), cli, s.URL, rotated, reply, []string{"powershell"})
	}
	r = a.Restore()
	if r.Tone == ToneError {
		t.Error("actual restore failed", r.Message)
	} else {
		probeAntigravityWindowsShells(t, filepath.Join(dir, "restored"), filepath.Join(evidence, "restored"), cli, "", "", reply, []string{"powershell"})
	}
}

func probeAntigravityWindowsShells(t *testing.T, dir, evidence, cli, url, key, reply string, kinds []string) {
	t.Helper()
	if err := os.MkdirAll(dir, 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(evidence, 0700); err != nil {
		t.Fatal(err)
	}
	shortcutNames := "@('powershell')"
	if len(kinds) == 2 {
		shortcutNames = "@('powershell','cmd')"
	}
	// A script launched via a normal Windows shortcut checks the environment
	// it naturally inherited. It never assigns gateway environment variables.
	quote := func(s string) string { return "'" + strings.ReplaceAll(s, "'", "''") + "'" }
	script := filepath.Join(dir, "probe.ps1")
	ps := fmt.Sprintf(`param([string]$Kind)
$ErrorActionPreference='Stop'
$result=[ordered]@{kind=$Kind; inherited=$false; explorerAncestor=$false; reply=$false; parents=@()}
try {
 $pidLookup=$PID
 for($i=0;$i -lt 10 -and $pidLookup -gt 0;$i++){
  $proc=Get-CimInstance Win32_Process -Filter "ProcessId=$pidLookup" -ErrorAction SilentlyContinue
  if(-not $proc){break}
  $result.parents+=@($proc.Name)
  if($proc.Name -ieq 'explorer.exe'){$result.explorerAncestor=$true;break}
  if($pidLookup -eq $proc.ParentProcessId){break}
  $pidLookup=$proc.ParentProcessId
 }
 $url=%s; $key=%s
 if([string]::IsNullOrEmpty($key)){
  $result.inherited=([string]::IsNullOrEmpty($env:AGY_LLM_GATEWAY_URL) -and [string]::IsNullOrEmpty($env:AGY_LLM_GATEWAY_API_KEY) -and [string]::IsNullOrEmpty($env:AGY_LLM_GATEWAY_WIRE_PROTOCOL) -and [string]::IsNullOrEmpty($env:AGY_LLM_GATEWAY_MODELS))
  $result.reply=$result.inherited
 } else {
  $result.inherited=($env:AGY_LLM_GATEWAY_URL -ceq $url -and $env:AGY_LLM_GATEWAY_API_KEY -ceq $key -and $env:AGY_LLM_GATEWAY_WIRE_PROTOCOL -ceq 'genai' -and $env:AGY_LLM_GATEWAY_MODELS -ceq 'gemini-3.8-flash')
 }
 if(-not [string]::IsNullOrEmpty($key) -and $result.inherited -and $result.explorerAncestor){
  $out=(& %s --print-timeout 25s -p 'Test confirmation' 2>&1 | Out-String)
  $result.reply=($LASTEXITCODE -eq 0 -and $out.Contains('%s'))
  if(-not $result.reply){$result.cliExit=$LASTEXITCODE; $result.requiresHTTPS=$out -match 'https'; $result.authenticationRequired=$out -match 'authentication required|not logged in'}
 }
} catch {$result.error=$_.Exception.GetType().Name}
$result | ConvertTo-Json -Compress | Set-Content -Encoding utf8 (Join-Path %s ($Kind+'.json'))
`, quote(url), quote(key), quote(cli), reply, quote(evidence))
	if os.Getenv("AUTO_CONNECT_DISCOVERY_TEST") == "1" && key == "sk-fake-explorer-probe" {
		ps = strings.ReplaceAll(ps, "$env:AGY_LLM_GATEWAY_MODELS -ceq 'gemini-3.8-flash'", "[string]::IsNullOrEmpty($env:AGY_LLM_GATEWAY_MODELS)")
	}
	if err := os.WriteFile(script, []byte(ps), 0600); err != nil {
		t.Fatal(err)
	}
	cmdFile := filepath.Join(dir, "probe.cmd")
	if err := os.WriteFile(cmdFile, []byte("@echo off\r\npowershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File \""+script+"\" cmd\r\n"), 0700); err != nil {
		t.Fatal(err)
	}
	launchFile := filepath.Join(dir, "launch.ps1")
	// Explorer receives a request to open an ordinary shortcut. Require the
	// script to prove an explorer ancestor; if the runner won't launch it,
	// the test remains unverified, not a pass.
	launchScript := fmt.Sprintf(`$ErrorActionPreference='Stop'
$w=New-Object -ComObject WScript.Shell
$dir=%s
$p=$w.CreateShortcut((Join-Path $dir 'powershell.lnk'))
$p.TargetPath="$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$p.Arguments='-NoProfile -ExecutionPolicy RemoteSigned -File "'+%s+'" powershell'
$p.Save()
$c=$w.CreateShortcut((Join-Path $dir 'cmd.lnk'))
$c.TargetPath="$env:SystemRoot\System32\cmd.exe"
$c.Arguments='/c ""'+%s+'""'
$c.Save()
if(-not (Get-Process explorer -ErrorAction SilentlyContinue)){throw 'No Explorer process in desktop session'}
foreach($name in %s){
 Start-Process explorer.exe -ArgumentList ('"'+(Join-Path $dir ($name+'.lnk'))+'"')
}
`, quote(dir), quote(script), quote(cmdFile), shortcutNames)
	if err := os.WriteFile(launchFile, []byte(launchScript), 0600); err != nil {
		t.Fatal(err)
	}
	if out, err := exec.Command("powershell.exe", "-NoProfile", "-File", launchFile).CombinedOutput(); err != nil {
		t.Errorf("Explorer shortcut launch limitation: %v %s", err, out)
		return
	}
	for _, kind := range kinds {
		p := filepath.Join(evidence, kind+".json")
		end := time.Now().Add(65 * time.Second)
		for time.Now().Before(end) {
			if _, err := os.Stat(p); err == nil {
				break
			}
			time.Sleep(time.Second)
		}
		b, err := os.ReadFile(p)
		if err != nil {
			t.Errorf("%s natural shortcut did not finish; unverified: %v", kind, err)
			continue
		}
		var r struct {
			Inherited        bool `json:"inherited"`
			ExplorerAncestor bool `json:"explorerAncestor"`
			Reply            bool `json:"reply"`
		}
		if err := json.Unmarshal([]byte(strings.TrimPrefix(string(b), "\ufeff")), &r); err != nil {
			t.Errorf("%s result parse: %v", kind, err)
			continue
		}
		if key == "" {
			t.Logf("%s native shortcut after restore: gatewayVariablesAbsent=%t explorerAncestor=%t", kind, r.Inherited, r.ExplorerAncestor)
		} else {
			t.Logf("%s native shortcut: inherited=%t explorerAncestor=%t authenticatedReply=%t", kind, r.Inherited, r.ExplorerAncestor, r.Reply)
		}
		if !r.Inherited || !r.ExplorerAncestor || !r.Reply {
			t.Errorf("%s actual shell inheritance not proven", kind)
		}
	}
}
