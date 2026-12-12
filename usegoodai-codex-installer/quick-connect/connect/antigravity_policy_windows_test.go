//go:build windows

package connect

import (
	"os"
	"path/filepath"
	"testing"

	"golang.org/x/sys/windows/registry"
)

func TestAntigravityRegistryGatewayNames(t *testing.T) {
	path := `Software\UseGoodAI\QuickConnectAntigravityTest-` + filepath.Base(filepath.Dir(t.TempDir()))
	key, existed, err := registry.CreateKey(registry.CURRENT_USER, path, registry.QUERY_VALUE|registry.SET_VALUE)
	if err != nil {
		t.Fatal(err)
	}
	if existed {
		key.Close()
		t.Fatal("refusing to reuse an existing test registry key")
	}
	defer registry.DeleteKey(registry.CURRENT_USER, path)
	defer key.Close()
	if err := key.SetStringValue("UnrelatedSetting", "unchanged"); err != nil {
		t.Fatal(err)
	}
	if err := checkAntigravityRegistryGateway(registry.CURRENT_USER, path, true); err != nil {
		t.Fatal(err)
	}
	if err := key.SetStringValue("agy_llm_gateway_url", "https://example.invalid"); err != nil {
		t.Fatal(err)
	}
	if err := checkAntigravityRegistryGateway(registry.CURRENT_USER, path, true); err != nil {
		t.Fatal("managed value blocked", err)
	}
	if err := checkAntigravityRegistryGateway(registry.CURRENT_USER, path, false); err == nil {
		t.Fatal("machine gateway not detected")
	}
	if err := key.SetStringValue("AGY_LLM_GATEWAY_HEADERS", "synthetic-only"); err != nil {
		t.Fatal(err)
	}
	if err := checkAntigravityRegistryGateway(registry.CURRENT_USER, path, true); err == nil {
		t.Fatal("unmanaged gateway value ignored")
	}
}

func TestAntigravityExternalUserSettings(t *testing.T) {
	path := filepath.Join(t.TempDir(), "settings.json")
	if err := checkAntigravityUserSettings(path); err != nil {
		t.Fatal("missing settings treated as conflict", err)
	}
	for _, tt := range []struct {
		data     string
		conflict bool
	}{
		{`{"theme":"dark","window":{"width":1200}}`, false},
		{`{"gateway":{}}`, false},
		{`{"gateway":{"url":"https://example.invalid","apiKey":"sk-fake-policy"}}`, false},
		{`{"gateway":{"enabled":false}}`, false},
		{`{"caCertPath":"C:/test/ca.pem"}`, false},
		{`{"gateway":`, true},
	} {
		if err := os.WriteFile(path, []byte(tt.data), 0600); err != nil {
			t.Fatal(err)
		}
		err := checkAntigravityUserSettings(path)
		if (err != nil) != tt.conflict {
			t.Fatalf("unexpected conflict decision: %v", err)
		}
	}
}
