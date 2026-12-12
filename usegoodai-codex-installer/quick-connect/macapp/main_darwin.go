//go:build darwin

package main

/*
#cgo CFLAGS: -mmacosx-version-min=12.0
#cgo LDFLAGS: -framework Cocoa -framework UniformTypeIdentifiers -mmacosx-version-min=12.0
#include <stdlib.h>
int clientState(const char *name, int stop);
*/
import "C"

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
	"unsafe"

	"github.com/wailsapp/wails/v2"
	"github.com/wailsapp/wails/v2/pkg/logger"
	"github.com/wailsapp/wails/v2/pkg/options"
	"github.com/wailsapp/wails/v2/pkg/options/assetserver"
	"github.com/wailsapp/wails/v2/pkg/options/mac"
	"github.com/wailsapp/wails/v2/pkg/runtime"

	"usegoodai-quick-connect/connect"
	"usegoodai-quick-connect/frontend"
	"usegoodai-quick-connect/imagetool"
)

func closeClient(name string) (found, left bool) {
	app := C.CString(name)
	defer C.free(unsafe.Pointer(app))
	if C.clientState(app, 1) == 0 {
		return false, false
	}
	until := time.Now().Add(4 * time.Second)
	for time.Now().Before(until) {
		if C.clientState(app, 0) == 0 {
			return true, false
		}
		time.Sleep(120 * time.Millisecond)
	}
	return true, true
}

func stopClients() connect.StopResult {
	codex, cLeft := closeClient("Codex")
	chat, gLeft := closeClient("ChatGPT")
	return connect.StopResult{Codex: codex, ChatGPT: chat, Left: cLeft || gLeft}
}

func antigravityCommand(path string, args []string) int {
	if len(args) == 1 && args[0] == "version" {
		fmt.Println(connect.MacVersion)
		return 0
	}
	if len(args) == 0 || strings.HasPrefix(args[0], "-") {
		args = append([]string{"connect"}, args...)
	}
	if info, err := os.Stdin.Stat(); err == nil && info.Mode()&os.ModeCharDevice == 0 && args[0] == "connect" {
		args = append(args, "--from-assistant")
	}
	cmd := exec.Command("/bin/bash", append([]string{path}, args...)...)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = os.Stdin, os.Stdout, os.Stderr
	if err := cmd.Run(); err != nil {
		if exit, ok := err.(*exec.ExitError); ok {
			return exit.ExitCode()
		}
		return 1
	}
	return 0
}

func main() {
	exe, err := os.Executable()
	if err != nil {
		os.Exit(1)
	}
	resource := filepath.Join(filepath.Dir(exe), "..", "Resources")
	native := filepath.Join(resource, "antigravity.sh")
	if len(os.Args) > 1 && os.Args[1] == "--antigravity" {
		os.Exit(antigravityCommand(native, os.Args[2:]))
	}
	home, err := os.UserHomeDir()
	if err != nil {
		os.Exit(1)
	}
	codexHome := filepath.Join(home, ".codex")
	service := &connect.Service{CodexHome: codexHome, ImageHome: codexHome, ModelsHome: codexHome,
		BaseURL: connect.BaseURL, Client: connect.NewHTTPClient(), Now: time.Now, StopClients: stopClients,
		Models: catalog{path: filepath.Join(resource, "codex-models.sh")}, NamesFile: connect.NamesFile()}
	if image := imagetool.Bundled(filepath.Join(home, "Library/Caches/UseGoodAI/QuickConnect/image-tool")); image != nil {
		service.Image = image
	}

	var ctx context.Context
	show := func() {
		runtime.WindowUnminimise(ctx)
		runtime.WindowShow(ctx)
	}
	app := &App{service: service, emit: func(raw string) { show(); runtime.EventsEmit(ctx, "import-link", raw) }}
	picker := connect.NewQuickConnect(connect.QuickOptions{
		Service: service, Mac: true, Context: func() context.Context { return ctx },
		Gateway: gateway{home: home, path: native, service: service, closeApp: func() { closeClient("Antigravity") }},
		Open:    func(url string) { runtime.BrowserOpenURL(ctx, url) },
		Copy:    func(value string) bool { return runtime.ClipboardSetText(ctx, value) == nil },
		Notify:  func(result connect.QuickView) { show(); runtime.EventsEmit(ctx, "quick-result", result) },
	})
	err = wails.Run(&options.App{
		Title: connect.ProductName, Width: 382, Height: 548, MinWidth: 356, MinHeight: 416,
		BackgroundColour: options.NewRGB(255, 255, 255),
		OnStartup:        func(c context.Context) { ctx = c },
		OnShutdown:       func(context.Context) { picker.Cancel() },
		AssetServer:      &assetserver.Options{Assets: frontend.MacFiles{}},
		Bind:             []interface{}{app, picker},
		Mac:              &mac.Options{OnUrlOpen: app.receive, DisableZoom: true},
		LogLevel:         logger.ERROR, LogLevelProduction: logger.ERROR,
	})
	if err != nil {
		fmt.Fprintln(os.Stderr, "无法打开接入助手。")
		os.Exit(1)
	}
}
