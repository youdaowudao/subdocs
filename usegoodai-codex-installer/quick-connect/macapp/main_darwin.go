//go:build darwin

package main

/*
#cgo CFLAGS: -mmacosx-version-min=12.0
#cgo LDFLAGS: -framework Cocoa -mmacosx-version-min=12.0
void runApplication(void);
void stopApplication(void);
*/
import "C"

import (
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"time"
	"usegoodai-quick-connect/connect"
)

const terminalScript = `on run argv
    tell application "Terminal"
        activate
        do script (item 1 of argv)
    end tell
end run`

const alertScript = `on run argv
    display alert "UseGoodAI中转快速接入助手" message (item 1 of argv) as critical
end run`

const chooseAppScript = `display dialog "选择要接入的软件" with title "UseGoodAI中转快速接入助手" buttons {"取消", "Codex", "Antigravity"} default button "Codex" cancel button "取消"
return button returned of result`

const chooseTargetScript = `display dialog "从旧版网站收到的密钥需要先选择用途。" with title "选择要导入密钥的工具" buttons {"取消", "Codex", "生图工具"} default button "取消" cancel button "取消"
return button returned of result`

// Cocoa needs the main thread.
func init() { runtime.LockOSThread() }

var (
	assistant *Assistant
	events    sync.WaitGroup
	clock     sync.Mutex
	lastEvent time.Time
	lastLink  time.Time
	handled   bool
)

func main() {
	executable, err := os.Executable()
	home, homeErr := os.UserHomeDir()
	if err != nil || homeErr != nil {
		showAlert(MessageOpenFailed + "找不到程序位置。")
		os.Exit(1)
	}
	nativeScript := filepath.Join(filepath.Dir(executable), "..", "Resources", "antigravity.sh")
	if len(os.Args) > 1 && os.Args[1] == "--antigravity" {
		args := os.Args[2:]
		if len(args) == 1 && args[0] == "version" {
			os.Stdout.WriteString(connect.MacVersion + "\n")
			return
		}
		if len(args) == 0 || strings.HasPrefix(args[0], "-") {
			args = append([]string{"connect"}, args...)
		}
		// Preserve the redirected stdin command interface as well as hidden
		// interactive input in the terminal menu.
		if info, err := os.Stdin.Stat(); err == nil && info.Mode()&os.ModeCharDevice == 0 && args[0] == "connect" {
			args = append(args, "--from-assistant")
		}
		cmd := exec.Command("/bin/bash", append([]string{nativeScript}, args...)...)
		cmd.Stdin, cmd.Stdout, cmd.Stderr = os.Stdin, os.Stdout, os.Stderr
		if err := cmd.Run(); err != nil {
			if code, ok := err.(*exec.ExitError); ok {
				os.Exit(code.ExitCode())
			}
			os.Stderr.WriteString(MessageOpenFailed + "\n")
			os.Exit(1)
		}
		return
	}
	assistant = &Assistant{
		Runner:       filepath.Join(filepath.Dir(executable), "..", "Resources", "run.command"),
		StateDir:     filepath.Join(home, stateDirName),
		OpenTerminal: openTerminal,
		Alert:        showAlert,
		ShowTerminal: func() { _ = exec.Command("/usr/bin/open", "-a", "Terminal").Run() },
		OpenImageTool: func() error {
			app := filepath.Join(filepath.Dir(executable), "..", "..", "..", "2.UseGoodAI生图工具.app")
			return exec.Command("/usr/bin/open", app).Run()
		},
		ChooseTarget: chooseTarget,
		ImportAntigravity: func(link connect.ImportLink) {
			cmd := exec.Command("/bin/bash", nativeScript, "connect", "--from-assistant")
			cmd.Stdin = strings.NewReader(link.Key + "\n")
			output, err := cmd.CombinedOutput()
			message := strings.TrimSpace(strings.ReplaceAll(string(output), link.Key, "[已隐藏]"))
			if message == "" && err != nil {
				message = MessageOpenFailed + "接入失败，配置未确认。"
			}
			showAlert(message)
		},
		HandoffTimeout: 5 * time.Minute,
	}
	clock.Lock()
	lastEvent = time.Now()
	clock.Unlock()
	go quitWhenIdle()
	C.runApplication()
}

func chooseTarget() string {
	output, err := exec.Command("/usr/bin/osascript", "-e", chooseTargetScript).Output()
	if err != nil {
		return ""
	}
	switch string(output) {
	case "Codex\n":
		return "codex"
	case "生图工具\n":
		return "image"
	default:
		return ""
	}
}

// quitWhenIdle ends the launcher a moment after the last event once nothing
// is in progress. A launcher started without any event quits after 10 s.
func quitWhenIdle() {
	for range time.Tick(250 * time.Millisecond) {
		clock.Lock()
		quiet := time.Since(lastEvent)
		seen := handled
		clock.Unlock()
		if assistant.Idle() && ((seen && quiet > 2*time.Second) || quiet > 10*time.Second) {
			C.stopApplication()
			return
		}
	}
}

func noteEvent(link bool) time.Time {
	clock.Lock()
	defer clock.Unlock()
	now := time.Now()
	lastEvent, handled = now, true
	if link {
		lastLink = now
	}
	return now
}

//export goOpenURL
func goOpenURL(url *C.char) {
	raw := C.GoString(url)
	noteEvent(true)
	assistant.begin()
	go func() {
		defer assistant.end()
		assistant.OpenLink(raw)
	}()
}

// goOpenApplication is a double click, or a click on the running app. If a
// link arrives right after, the link wins and no clipboard window opens.
//
//export goOpenApplication
func goOpenApplication() {
	at := noteEvent(false)
	assistant.begin()
	go func() {
		defer assistant.end()
		time.Sleep(500 * time.Millisecond)
		clock.Lock()
		linked := !lastLink.Before(at.Add(-time.Second))
		clock.Unlock()
		if !linked {
			output, err := exec.Command("/usr/bin/osascript", "-e", chooseAppScript).Output()
			if err != nil {
				return
			}
			switch string(output) {
			case "Codex\n":
				assistant.Open()
			case "Antigravity\n":
				executable, err := os.Executable()
				if err != nil {
					showAlert(MessageOpenFailed)
					return
				}
				if err = openTerminal(shellQuote(executable) + " --antigravity menu"); err != nil {
					showAlert(MessageOpenFailed + err.Error())
				}
			}
		}
	}()
}

func openTerminal(command string) error {
	output, err := exec.Command("/usr/bin/osascript", "-e", terminalScript, command).CombinedOutput()
	if err != nil {
		return &openError{string(output)}
	}
	return nil
}

type openError struct{ output string }

func (e *openError) Error() string { return e.output }

func showAlert(message string) {
	_ = exec.Command("/usr/bin/osascript", "-e", alertScript, message).Start()
}
