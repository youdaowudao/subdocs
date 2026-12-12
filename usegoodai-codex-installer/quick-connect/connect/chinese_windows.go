//go:build windows

package connect

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"syscall"
	"unicode/utf16"
	"unsafe"

	"golang.org/x/sys/windows"
)

// A visible console needs its own standard handles. os/exec installs the
// GUI parent's redirected handles, so use CreateProcess without that flag.
func startConsole(shell string, args, env []string, directory string) (windows.Handle, error) {
	if shell == "" {
		shell = filepath.Join(os.Getenv("SystemRoot"), "System32", "WindowsPowerShell", "v1.0", "powershell.exe")
	}
	resolved, err := exec.LookPath(shell)
	if err != nil {
		return 0, err
	}
	application, err := windows.UTF16PtrFromString(resolved)
	if err != nil {
		return 0, err
	}
	words := append([]string{resolved}, args...)
	for i := range words {
		words[i] = syscall.EscapeArg(words[i])
	}
	command, err := windows.UTF16PtrFromString(strings.Join(words, " "))
	if err != nil {
		return 0, err
	}
	var cwd *uint16
	if directory != "" {
		cwd, err = windows.UTF16PtrFromString(directory)
		if err != nil {
			return 0, err
		}
	}
	sort.Slice(env, func(i, j int) bool { return strings.ToUpper(env[i]) < strings.ToUpper(env[j]) })
	block := utf16.Encode([]rune(strings.Join(env, "\x00") + "\x00\x00"))
	startup := windows.StartupInfo{Cb: uint32(unsafe.Sizeof(windows.StartupInfo{}))}
	var process windows.ProcessInformation
	const flags = windows.CREATE_NEW_CONSOLE | windows.CREATE_UNICODE_ENVIRONMENT
	if err := windows.CreateProcess(application, command, nil, nil, false, flags, &block[0], cwd, &startup, &process); err != nil {
		return 0, err
	}
	windows.CloseHandle(process.Thread)
	return process.Process, nil
}

// StartPowerShellConsole gives an interactive installer its own keyboard and
// screen. The launcher exits without waiting for the user to close the console.
func StartPowerShellConsole(args, env []string) error {
	handle, err := startConsole("", args, env, "")
	if err != nil {
		return err
	}
	windows.CloseHandle(handle)
	return nil
}

func runChinesePowerShell(shell string, args, env []string, directory string) (uint32, error) {
	handle, err := startConsole(shell, args, env, directory)
	if err != nil {
		return 0, err
	}
	defer windows.CloseHandle(handle)
	if _, err := windows.WaitForSingleObject(handle, windows.INFINITE); err != nil {
		return 0, err
	}
	var code uint32
	if err := windows.GetExitCodeProcess(handle, &code); err != nil {
		return 0, fmt.Errorf("无法读取 PowerShell 结果：%w", err)
	}
	return code, nil
}
