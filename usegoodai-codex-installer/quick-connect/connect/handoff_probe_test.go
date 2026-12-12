package connect

import (
	"flag"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// Compiled as a test executable in the browser matrix. Exercise the same
// loopback listener as the signed application; no helper settings are touched.
var browserProbe = flag.String("browser-probe", "", "isolated evidence directory")
var browserOrigin = flag.String("browser-site", "", "synthetic site")
var browserCase = flag.String("browser-case", "", "full, partial or timeout")

func TestBrowserProbe(t *testing.T) {
	if *browserProbe == "" {
		t.Skip("requires the disposable browser matrix")
	}
	site, err := url.Parse(*browserOrigin)
	if err != nil || (site.Hostname() != "127.0.0.1" && (site.Scheme != "https" || !strings.HasSuffix(site.Hostname(), ".subdocs.pages.dev"))) {
		t.Fatal("not a fixture")
	}
	apps := []string{"codex", "image", "claude", "antigravity"}
	timeout := 40 * time.Second
	// A separate, locally running site may need time to exercise login.
	if site.Hostname() == "127.0.0.1" && os.Getenv("LOCAL_SITE_INTEGRATION") == "1" {
		timeout = handoffLifetime
	}
	switch *browserCase {
	case "timeout":
		timeout = 7 * time.Second
	case "partial":
		apps = apps[:2]
	case "full":
	default:
		t.Fatal("unknown case")
	}
	put := func(name, content string) {
		if err := os.WriteFile(filepath.Join(*browserProbe, name), []byte(content+"\n"), 0600); err != nil {
			t.Fatal(err)
		}
	}
	received := make(chan []Credential, 1)
	h, err := newHandoff(*browserOrigin, apps, timeout, func(_ *handoff, result []Credential) { received <- result })
	if err != nil {
		t.Fatal(err)
	}
	defer h.close()
	put("address", strings.TrimPrefix(h.local, "http://"))
	put("start", h.start)
	defer os.Remove(filepath.Join(*browserProbe, "start"))
	select {
	case result := <-received:
		if result == nil {
			put("closed", "timeout")
			return
		}
		if len(result) != len(apps) {
			t.Fatal("missing result")
		}
		for i, item := range result {
			if item.App != apps[i] {
				t.Fatal("wrong application")
			}
			if *browserCase == "partial" && item.App == "image" {
				if item.Error != siteError("NO_GROUP") || item.Key != "" {
					t.Fatal("missing failure")
				}
				continue
			}
			if item.Key != "test-"+item.App+strings.Repeat("x", 123-len(item.App)) || item.Name != displayName(strings.Repeat("测试", 50)) || (i == 0 && item.Notice != "INSUFFICIENT_BALANCE") {
				t.Fatal("invalid synthetic result")
			}
		}
		put("received", "exact synthetic payload and app set, strict loopback origin and one-time cryptographic checks passed")
		put("closed", "callback")
	case <-time.After(timeout + 6*time.Second):
		t.Fatal("listener did not finish")
	}
}
