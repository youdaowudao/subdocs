package main

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"

	"github.com/wailsapp/wails/v2/pkg/options"
	"usegoodai-quick-connect/connect"
)

func TestKeepsAllLinksReceivedBeforeTheWindowIsReady(t *testing.T) {
	const launch = "usegoodai://import?v=2&app=image&key=sk-image-fixture"
	const second = "usegoodai://import?v=2&app=codex&key=sk-codex-fixture"
	const antigravity = "usegoodai://import?v=2&app=antigravity&key=sk-antigravity-fixture"
	// Production always supplies a service; Antigravity reuses its base URL.
	app := newApp(&connect.Service{BaseURL: connect.BaseURL}, launch)
	app.secondInstance(options.SecondInstanceData{Args: []string{second}})
	app.secondInstance(options.SecondInstanceData{Args: []string{antigravity}})
	app.secondInstance(options.SecondInstanceData{Args: []string{launch}})
	if got := app.TakeLaunchLinks(); !slices.Equal(got, []string{launch, second, antigravity, launch}) {
		t.Fatal("links received before startup must drain in order")
	}
	if len(app.TakeLaunchLinks()) != 0 {
		t.Fatal("the startup links were returned twice")
	}
}

func TestCheckAssistantUpdateReportsLatestAndFailureSeparately(t *testing.T) {
	previous := assistantUpdateDownloadURL
	t.Cleanup(func() { assistantUpdateDownloadURL = previous })
	t.Setenv("LOCALAPPDATA", t.TempDir())
	app := &App{ctx: context.Background()}
	release := assistantRelease{Version: "99.0.0", Size: 1, SHA256: strings.Repeat("a", 64)}

	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/new/" + assistantReleaseFile:
			_ = json.NewEncoder(w).Encode(release)
		case "/latest/" + assistantReleaseFile:
			current := release
			current.Version = connect.Version
			_ = json.NewEncoder(w).Encode(current)
		case "/invalid/" + assistantReleaseFile:
			_, _ = w.Write([]byte("{}"))
		case "/truncated/" + assistantReleaseFile:
			w.Header().Set("Content-Length", "100")
			_, _ = w.Write([]byte("{"))
		default:
			http.NotFound(w, r)
		}
	}))
	defer server.Close()
	for _, tc := range []struct{ path, version, problem string }{
		{"new", release.Version, ""},
		{"invalid", "", "版本信息无效"},
		{"truncated", "", "无法连接下载站"},
		{"missing", "", "HTTP 404"},
		{"latest", "", ""},
	} {
		t.Run(tc.path, func(t *testing.T) {
			assistantUpdateDownloadURL = server.URL + "/" + tc.path + "/"
			version, err := app.CheckAssistantUpdate()
			if version != tc.version || (tc.problem == "" && err != nil) ||
				(tc.problem != "" && (err == nil || !strings.Contains(err.Error(), tc.problem))) {
				t.Fatalf("CheckAssistantUpdate() = %q, %v", version, err)
			}
		})
	}
	if app.assistantUpdate.Version != "" {
		t.Fatal("a successful check with no newer version must clear the old release")
	}
	server.Close()
	if version, err := app.CheckAssistantUpdate(); version != "" || err == nil || !strings.Contains(err.Error(), "无法连接下载站") {
		t.Fatalf("check with network unavailable = %q, %v", version, err)
	}
	t.Setenv("LOCALAPPDATA", "")
	if version, err := app.CheckAssistantUpdate(); version != "" || err == nil || !strings.Contains(err.Error(), "更新目录") {
		t.Fatalf("check without a cache directory = %q, %v", version, err)
	}
}
