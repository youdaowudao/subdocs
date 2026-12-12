package connect

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"fmt"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func newTestService(t *testing.T, status int, body string, stop StopResult) (*Service, *int) {
	t.Helper()
	stops := 0
	usage := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(status)
		_, _ = w.Write([]byte(body))
	}))
	t.Cleanup(usage.Close)
	return &Service{
		CodexHome: filepath.Join(t.TempDir(), ".codex"),
		BaseURL:   usage.URL,
		Client:    NewHTTPClient(),
		Now:       func() time.Time { return fixedTime },
		StopClients: func() StopResult {
			stops++
			return stop
		},
	}, &stops
}

func TestConnectMessages(t *testing.T) {
	running := StopResult{Codex: true}
	stuck := StopResult{Codex: true, Left: true}
	cases := []struct {
		name    string
		status  int
		body    string
		stop    StopResult
		key     string
		tone    string
		message string
		written bool
	}{
		{"success, Codex closed", 200, `{"isValid":true,"remaining":12.345}`, running, fixtureKey, ToneSuccess,
			"余额 $12.35。" + MessageClosed, true},
		{"success, Codex not running", 200, `{"isValid":true,"remaining":7}`, StopResult{}, " " + fixtureKey + "\n", ToneSuccess,
			"余额 $7.00。", true},
		{"success without balance", 200, `{"isValid":true,"planName":"Pro"}`, StopResult{}, fixtureKey, ToneSuccess,
			"", true},
		{"zero balance", 200, `{"isValid":true,"remaining":0}`, StopResult{}, fixtureKey, ToneWarning, MessageNoBalance, true},
		{"zero balance, Codex closed", 200, `{"isValid":true,"remaining":0}`, running, fixtureKey, ToneWarning, MessageNoBalance + MessageClosed, true},
		{"zero balance, Codex stuck", 200, `{"isValid":true,"remaining":-1}`, stuck, fixtureKey, ToneWarning, MessageNoBalance + MessageNotClosed, true},
		{"Codex could not be closed", 200, `{"isValid":true,"remaining":3}`, stuck, fixtureKey, ToneWarning, "余额 $3.00。" + MessageNotClosed, true},
		{"rejected 401", 401, `{}`, running, fixtureKey, ToneWarning, MessageRejected + MessageClosed, true},
		{"rejected 403", 403, `{}`, running, fixtureKey, ToneWarning, MessageRejected + MessageClosed, true},
		{"invalid", 401, `{"code":"INVALID_API_KEY"}`, running, fixtureKey, ToneWarning, "密钥不存在或已删除。" + MessageClosed, true},
		{"ip limited", 403, `{"code":"ACCESS_DENIED"}`, running, fixtureKey, ToneWarning, "当前 IP 不在密钥允许的范围内。" + MessageClosed, true},
		{"quota", 429, `{"code":"API_KEY_QUOTA_EXHAUSTED"}`, running, fixtureKey, ToneWarning, "密钥额度已用完。" + MessageClosed, true},
		{"quota limited", 200, `{"isValid":true,"status":"quota_exhausted","remaining":0}`, running, fixtureKey, ToneWarning, "密钥额度已用完。" + MessageClosed, true},
		{"expired", 200, `{"isValid":true,"expires_at":"2020-01-01T10:00:00Z"}`, running, fixtureKey, ToneWarning, "密钥已过期。" + MessageClosed, true},
		{"disabled", 200, `{"isValid":false}`, running, fixtureKey, ToneWarning, MessageDisabled + MessageClosed, true},
		{"server error", 503, `{}`, running, fixtureKey, ToneWarning, "服务器异常（HTTP 503），未查到余额。" + MessageClosed, true},
		{"answer not understood", 200, `<html>`, running, fixtureKey, ToneWarning, "服务器异常（返回内容异常），未查到余额。" + MessageClosed, true},
		{"bad format", 200, `{"isValid":true}`, running, "pk-abc", ToneError, MessageBadFormat, false},
		{"masked demo key", 200, `{"isValid":true}`, running, "sk-9f0a66668****c4cfb432", ToneError, MessageBadFormat, false},
		{"empty", 200, `{"isValid":true}`, running, "  ", ToneError, MessageEmptyKey, false},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			service, stops := newTestService(t, c.status, c.body, c.stop)
			result := service.Connect(context.Background(), c.key, "")
			if result.Tone != c.tone || result.Message != c.message {
				t.Fatalf("got %s %q\nwant %s %q", result.Tone, result.Message, c.tone, c.message)
			}
			if wantAction := c.message == MessageEmptyKey; (result.Action == ActionOpenSite) != wantAction {
				t.Fatalf("action = %q", result.Action)
			}
			if c.written != result.Imported {
				t.Fatal("wrong readback indicator")
			}
			if c.written {
				if *stops != 1 || result.Status.State != StateUseGoodAI || result.Status.Key != MaskKey(fixtureKey) {
					t.Fatalf("after writing: stops %d, status %+v", *stops, result.Status)
				}
			} else {
				if *stops != 0 || result.Status.State != StateNone {
					t.Fatalf("nothing may change: stops %d, status %+v", *stops, result.Status)
				}
				assertOnlyFiles(t, service.CodexHome)
			}
		})
	}
}

func TestNetworkFailureMessages(t *testing.T) {
	closed := httptest.NewServer(http.NotFoundHandler())
	offline := &Service{CodexHome: filepath.Join(t.TempDir(), ".codex"), BaseURL: closed.URL, Client: NewHTTPClient(),
		Now: func() time.Time { return fixedTime }, StopClients: func() StopResult { return StopResult{} }}
	closed.Close()
	if result := offline.Connect(context.Background(), fixtureKey, ""); result.Message != MessageOffline {
		t.Fatalf("offline: %q", result.Message)
	}

	slow := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { <-r.Context().Done() }))
	defer slow.Close()
	client := NewHTTPClient()
	client.Timeout = 200 * time.Millisecond
	timeout := &Service{CodexHome: offline.CodexHome, BaseURL: slow.URL, Client: client, Now: offline.Now, StopClients: offline.StopClients}
	if result := timeout.Connect(context.Background(), fixtureKey, ""); result.Message != MessageTimeout {
		t.Fatalf("timeout: %q", result.Message)
	}
	if _, k := readStatus(offline.CodexHome); k != fixtureKey {
		t.Fatal("timeout prevented local write")
	}
}

// TestCertificateFailureMessages: Windows PowerShell reports a wrong clock
// and an untrusted certificate alike as "未能为 SSL/TLS 安全通道建立信任关系"
// (reproduced on the Windows runners); the window names the cause and what
// to click instead of "网络不通".
func TestCertificateFailureMessages(t *testing.T) {
	server := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		t.Error("a request got past a failed certificate check")
	}))
	defer server.Close()
	roots := x509.NewCertPool()
	roots.AddCert(server.Certificate())
	skewedClient := func(clock time.Time) *http.Client {
		client := NewHTTPClient()
		client.Transport = &http.Transport{TLSClientConfig: &tls.Config{RootCAs: roots, Time: func() time.Time { return clock }}}
		return client
	}
	home := filepath.Join(t.TempDir(), ".codex")
	noStop := func() StopResult { return StopResult{} }
	shown := time.Date(2026, 10, 8, 13, 49, 0, 0, time.Local)

	for _, clock := range []time.Time{time.Date(1960, 1, 1, 0, 0, 0, 0, time.UTC), time.Date(2100, 1, 1, 0, 0, 0, 0, time.UTC)} {
		service := &Service{CodexHome: home, BaseURL: server.URL, Client: skewedClient(clock), Now: func() time.Time { return shown }, StopClients: noStop}
		result := service.Connect(context.Background(), fixtureKey, "")
		for _, want := range []string{"证书时间异常", "电脑的日期和时间"} {
			if !strings.Contains(result.Message, want) {
				t.Errorf("clock %v: %q lacks %q", clock.Year(), result.Message, want)
			}
		}
	}

	untrusted := &Service{CodexHome: home, BaseURL: server.URL, Client: NewHTTPClient(), Now: time.Now, StopClients: noStop}
	result := untrusted.Connect(context.Background(), fixtureKey, "")
	if !strings.Contains(result.Message, "无法验证服务器的安全证书") || !result.Imported {
		t.Fatalf("untrusted: %q", result.Message)
	}
	if _, k := readStatus(home); k != fixtureKey {
		t.Fatal("TLS trouble prevented local write")
	}
}

func TestEmptyKeyWhenConnected(t *testing.T) {
	service, _ := newTestService(t, 200, `{"isValid":true,"remaining":1}`, StopResult{})
	service.Connect(context.Background(), fixtureKey, "")
	result := service.Connect(context.Background(), "", "")
	if result.Message != MessageEmptyKeyConnected || result.Action != ActionOpenSite || result.Status.State != StateUseGoodAI {
		t.Fatalf("%+v", result)
	}
}

func TestImportRemembersName(t *testing.T) {
	service, _ := newTestService(t, 200, `{"isValid":true,"remaining":1}`, StopResult{})
	service.NamesFile = filepath.Join(t.TempDir(), "names", "key-names.json")
	if result := service.Connect(context.Background(), fixtureKey, "工作电脑"); result.Status.Name != "工作电脑" {
		t.Fatalf("after import: %+v", result.Status)
	}
	// Pasting the same key later keeps the name.
	if result := service.Connect(context.Background(), fixtureKey, ""); result.Status.Name != "工作电脑" {
		t.Fatalf("after paste: %+v", result.Status)
	}
	data := readFile(t, service.NamesFile)
	if strings.Contains(data, fixtureKey) || strings.Contains(data, MaskKey(fixtureKey)) {
		t.Fatal("the names file must not hold the key")
	}
	// Another key has no name; the old one keeps its own.
	other := fixtureKey + "x"
	if result := service.Connect(context.Background(), other, ""); result.Status.Name != "" {
		t.Fatalf("other key: %+v", result.Status)
	}
	if result := service.Connect(context.Background(), other, "家里"); result.Status.Name != "家里" {
		t.Fatalf("renamed: %+v", result.Status)
	}
	if lookupName(service.NamesFile, fixtureKey) != "工作电脑" {
		t.Fatal("older name lost")
	}
	for i := 0; i < maxNames+5; i++ {
		if err := rememberName(service.NamesFile, fmt.Sprintf("sk-%d", i), "n"); err != nil {
			t.Fatal(err)
		}
	}
	if got := len(readNames(service.NamesFile)); got != maxNames {
		t.Fatalf("%d names kept", got)
	}
	if restored := service.Restore(); restored.Status.Name != "" {
		t.Fatalf("after restore: %+v", restored.Status)
	}
	// No names file configured: nothing is kept and nothing fails.
	plain, _ := newTestService(t, 200, `{"isValid":true,"remaining":1}`, StopResult{})
	if result := plain.Connect(context.Background(), fixtureKey, "x"); result.Tone != ToneSuccess || result.Status.Name != "" {
		t.Fatalf("%+v", result)
	}
}

func TestConnectKeepsOldConfigWhenWriteFails(t *testing.T) {
	service, stops := newTestService(t, 200, `{"isValid":true,"remaining":1}`, StopResult{Codex: true})
	writeFile(t, filepath.Join(service.CodexHome, "config.toml"), "official config")
	renameFile = func(string, string) error { return &osPathError }
	defer func() { renameFile = defaultRename }()
	result := service.Connect(context.Background(), fixtureKey, "")
	if result.Tone != ToneError || result.Message != "写入 Codex 配置失败：拒绝访问。原配置没有改动，可以重试。" {
		t.Fatalf("got %q", result.Message)
	}
	// Codex is closed before writing, so it is closed even when the write fails.
	if *stops != 1 || readFile(t, filepath.Join(service.CodexHome, "config.toml")) != "official config" {
		t.Fatal("a failed write must keep the config")
	}
}

func TestParseLinkMessages(t *testing.T) {
	service, _ := newTestService(t, 200, `{}`, StopResult{})
	for link, want := range map[string]string{
		"usegoodai://import?v=1&app=codex":                                          MessageLinkIncomplete,
		"usegoodai://import?v=3&app=codex&key=" + fixtureKey:                        MessageLinkUnsupported,
		"usegoodai://import?v=1&app=gemini&key=" + fixtureKey:                       MessageLinkUnsupported,
		"usegoodai://import?v=1&app=codex&key=" + fixtureKey + "&base_url=http://x": MessageLinkIncomplete,
	} {
		result := service.ParseLink(link)
		if result.OK || result.Result.Message != want || result.Result.Tone != ToneError {
			t.Fatalf("%s: %+v", link, result)
		}
	}
	ok := service.ParseLink("usegoodai://import/?v=1&app=codex&key=" + fixtureKey + "&name=%E5%B7%A5%E4%BD%9C")
	if !ok.OK || ok.Key != fixtureKey || ok.Name != "工作" || !ok.NeedsTarget {
		t.Fatalf("%+v", ok)
	}
}

func TestRestoreMessages(t *testing.T) {
	service, stops := newTestService(t, 200, `{"isValid":true,"remaining":1}`, StopResult{ChatGPT: true})
	if result := service.Connect(context.Background(), fixtureKey, ""); result.Tone != ToneSuccess {
		t.Fatal(result.Message)
	}
	result := service.Restore()
	if result.Tone != ToneSuccess || result.Message != MessageRestored || result.Status.State != StateNone || *stops != 2 {
		t.Fatalf("%+v stops %d", result, *stops)
	}

	stuck, _ := newTestService(t, 200, `{}`, StopResult{Codex: true, Left: true})
	if result := stuck.Restore(); result.Tone != ToneWarning || result.Message != MessageRestoredOpen {
		t.Fatalf("%+v", result)
	}

	broken, brokenStops := newTestService(t, 200, `{}`, StopResult{})
	writeFile(t, filepath.Join(broken.CodexHome, "config.toml"), "model = \"x\"\n")
	writeFile(t, filepath.Join(broken.CodexHome, "auth.json"), "{}")
	renameFile = func(string, string) error { return &osPathError }
	result = broken.Restore()
	renameFile = defaultRename
	if result.Tone != ToneError || result.Message != "恢复官方登录失败：拒绝访问。原配置没有改动，可以重试。" || *brokenStops != 0 {
		t.Fatalf("%+v", result)
	}
}

func TestFormatUSD(t *testing.T) {
	for amount, want := range map[float64]string{0: "$0.00", 2: "$2.00", 12.345: "$12.35", 0.004: "$0.00", 1234.5: "$1234.50"} {
		if got := FormatUSD(amount); got != want {
			t.Errorf("FormatUSD(%v) = %q, want %q", amount, got, want)
		}
	}
}
