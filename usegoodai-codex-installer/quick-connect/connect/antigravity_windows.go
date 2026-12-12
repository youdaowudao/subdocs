//go:build windows

package connect

import (
	"encoding/json"
	"errors"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows/registry"
)

func antigravityWindowsDefaultPaths() []string {
	var paths []string
	if dir, err := os.UserCacheDir(); err == nil && dir != "" {
		paths = append(paths, filepath.Join(dir, "Programs", "Antigravity", "Antigravity.exe"))
	}
	for _, name := range []string{"ProgramFiles", "ProgramFiles(x86)", "ProgramW6432"} {
		if dir := os.Getenv(name); dir != "" {
			paths = append(paths, filepath.Join(dir, "Antigravity", "Antigravity.exe"))
		}
	}
	return paths
}

func antigravityRegistryString(key registry.Key, name string) string {
	value, kind, err := key.GetStringValue(name)
	if err != nil {
		return ""
	}
	if kind == registry.EXPAND_SZ {
		if expanded, err := registry.ExpandString(value); err == nil {
			value = expanded
		}
	}
	return strings.TrimSpace(value)
}

func antigravityRegistryExe(value string) string {
	// DisplayIcon may be quoted and end with a resource index (",0").
	end := strings.LastIndex(strings.ToLower(value), ".exe")
	if end < 0 {
		return ""
	}
	path := strings.Trim(strings.TrimSpace(value[:end+4]), `"`)
	if !filepath.IsAbs(path) || !strings.EqualFold(filepath.Base(path), "Antigravity.exe") {
		return ""
	}
	return path
}

func antigravityWindowsRegisteredPaths() []string {
	var paths []string
	const uninstall = `Software\Microsoft\Windows\CurrentVersion\Uninstall`
	const appPaths = `Software\Microsoft\Windows\CurrentVersion\App Paths\Antigravity.exe`
	for _, root := range []registry.Key{registry.CURRENT_USER, registry.LOCAL_MACHINE} {
		for _, view := range []uint32{registry.WOW64_64KEY, registry.WOW64_32KEY} {
			if key, err := registry.OpenKey(root, appPaths, registry.QUERY_VALUE|view); err == nil {
				paths = append(paths, antigravityRegistryExe(antigravityRegistryString(key, "")))
				key.Close()
			}
			parent, err := registry.OpenKey(root, uninstall, registry.ENUMERATE_SUB_KEYS|view)
			if err != nil {
				continue
			}
			names, err := parent.ReadSubKeyNames(-1)
			parent.Close()
			if err != nil {
				continue
			}
			for _, name := range names {
				entry, err := registry.OpenKey(root, uninstall+`\`+name, registry.QUERY_VALUE|view)
				if err != nil {
					continue
				}
				display := strings.ToLower(antigravityRegistryString(entry, "DisplayName"))
				if display == "antigravity" || display == "google antigravity" || display == "antigravity app" || display == "google antigravity app" {
					if dir := strings.Trim(antigravityRegistryString(entry, "InstallLocation"), `"`); filepath.IsAbs(dir) {
						paths = append(paths, filepath.Join(dir, "Antigravity.exe"))
					}
					paths = append(paths, antigravityRegistryExe(antigravityRegistryString(entry, "DisplayIcon")))
				}
				entry.Close()
			}
		}
	}
	return paths
}

type windowsAntigravityEnv struct{}

func newAntigravityEnvStore() antigravityEnvStore { return windowsAntigravityEnv{} }

// The official administrator configuration takes priority over the user's
// environment, and extra gateway variables can be merged field by field.
// Inspect only configuration presence/names; never expose values or change
// machine-level or organization-managed settings.
func (windowsAntigravityEnv) CheckCompatibility() error {
	programData := os.Getenv("ProgramData")
	if !filepath.IsAbs(programData) {
		return errors.New("无法确定 Windows 系统配置目录。")
	}
	policy := filepath.Join(programData, "Antigravity", "admin_settings.json")
	if _, err := os.Lstat(policy); !os.IsNotExist(err) {
		if err == nil {
			return errors.New("检测到 Antigravity 系统管理员配置，可能由组织管理。助手不会覆盖它。")
		}
		return errors.New("无法检查 Antigravity 系统管理员配置。")
	}
	if err := checkAntigravityRegistryGateway(registry.LOCAL_MACHINE, `SYSTEM\CurrentControlSet\Control\Session Manager\Environment`, false); err != nil {
		return err
	}
	if err := checkAntigravityRegistryGateway(registry.CURRENT_USER, "Environment", true); err != nil {
		return err
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return errors.New("无法确定当前用户配置目录。")
	}
	return checkAntigravityUserSettings(filepath.Join(home, ".antigravity", "settings.json"))
}

func checkAntigravityRegistryGateway(root registry.Key, path string, allowManaged bool) error {
	key, err := registry.OpenKey(root, path, registry.QUERY_VALUE)
	if errors.Is(err, registry.ErrNotExist) {
		return nil
	}
	if err != nil {
		return errors.New("无法检查现有 Antigravity 网关环境变量。")
	}
	defer key.Close()
	names, err := key.ReadValueNames(-1)
	if err != nil {
		return errors.New("无法检查现有 Antigravity 网关环境变量。")
	}
	for _, name := range names {
		name = strings.ToUpper(name)
		if !strings.HasPrefix(name, "AGY_LLM_GATEWAY_") {
			continue
		}
		managed := false
		for _, owned := range antigravityVariables {
			if name == owned {
				managed = true
				break
			}
		}
		if !allowManaged || !managed {
			return errors.New("检测到其他 Antigravity 网关环境配置。请先检查现有设置，避免混用不同网关。")
		}
	}
	return nil
}

func checkAntigravityUserSettings(path string) error {
	info, err := os.Lstat(path)
	if os.IsNotExist(err) {
		return nil
	}
	const maxSettings = 1 << 20
	if err != nil || !info.Mode().IsRegular() || info.Size() > maxSettings {
		return errors.New("无法安全检查现有 Antigravity 用户配置。")
	}
	file, err := os.Open(path)
	if err != nil {
		return errors.New("无法读取现有 Antigravity 用户配置。")
	}
	defer file.Close()
	data, err := io.ReadAll(io.LimitReader(file, maxSettings+1))
	var settings struct {
		Gateway map[string]json.RawMessage `json:"gateway"`
		CACert  string                     `json:"caCertPath"`
	}
	if err != nil || len(data) > maxSettings || json.Unmarshal(data, &settings) != nil {
		return errors.New("无法解析现有 Antigravity 用户配置。")
	}
	// Gateway address, key and protocol in this lower-priority file are
	// overridden together by the user environment. Preserve unrelated fields.
	return nil
}

func readAntigravityRegistryValue(key registry.Key, name string) (antigravityEnvValue, error) {
	v, kind, err := key.GetStringValue(name)
	if errors.Is(err, registry.ErrNotExist) {
		return antigravityEnvValue{}, nil
	}
	if err != nil {
		return antigravityEnvValue{}, err
	}
	return antigravityEnvValue{Value: v, Type: kind, Present: true}, nil
}

func (windowsAntigravityEnv) Read() (map[string]antigravityEnvValue, error) {
	values := map[string]antigravityEnvValue{}
	key, err := registry.OpenKey(registry.CURRENT_USER, "Environment", registry.QUERY_VALUE)
	if errors.Is(err, registry.ErrNotExist) {
		return values, nil
	}
	if err != nil {
		return nil, err
	}
	defer key.Close()
	for _, name := range antigravityVariables {
		v, err := readAntigravityRegistryValue(key, name)
		if err != nil {
			return nil, err
		}
		if v.Present {
			values[name] = v
		}
	}
	return values, nil
}
func (w windowsAntigravityEnv) Write(previous, values map[string]antigravityEnvValue) error {
	key, _, err := registry.CreateKey(registry.CURRENT_USER, "Environment", registry.QUERY_VALUE|registry.SET_VALUE)
	if err != nil {
		return err
	}
	defer key.Close()
	set := func(name string, v antigravityEnvValue) error {
		if !v.Present {
			err := key.DeleteValue(name)
			if errors.Is(err, registry.ErrNotExist) {
				return nil
			}
			return err
		}
		if v.Type == registry.EXPAND_SZ {
			return key.SetExpandStringValue(name, v.Value)
		}
		return key.SetStringValue(name, v.Value)
	}
	// Verify the exact snapshot that the caller used for its backup. Do not
	// silently take a newer snapshot and overwrite another program's edit.
	for _, name := range antigravityVariables {
		current, readErr := readAntigravityRegistryValue(key, name)
		if readErr != nil || current != previous[name] {
			return errors.New("网关环境变量在写入前发生变化")
		}
	}
	var written []string
	rollback := func(cause error) error {
		for _, name := range written {
			current, readErr := readAntigravityRegistryValue(key, name)
			// Preserve an edit made by another program after our write.
			if readErr != nil || current != values[name] || set(name, previous[name]) != nil {
				cause = errors.Join(cause, errAntigravityEnvRollback)
				continue
			}
			restored, readErr := readAntigravityRegistryValue(key, name)
			if readErr != nil || restored != previous[name] {
				cause = errors.Join(cause, errAntigravityEnvRollback)
			}
		}
		return cause
	}
	for _, name := range antigravityVariables {
		current, readErr := readAntigravityRegistryValue(key, name)
		if readErr != nil || current != previous[name] {
			return rollback(errors.New("网关环境变量在写入前发生变化"))
		}
		if current == values[name] {
			continue
		}
		if err := set(name, values[name]); err != nil {
			return rollback(err)
		}
		written = append(written, name)
	}
	for _, name := range antigravityVariables {
		current, readErr := readAntigravityRegistryValue(key, name)
		if readErr != nil || current != values[name] {
			return rollback(errors.New("网关环境变量读回不一致"))
		}
	}
	return nil
}

func (windowsAntigravityEnv) Refresh() error {
	// Notify Explorer and other shell processes only after persistence and
	// profile commit. A timeout does not undo the persisted configuration.
	text, _ := syscall.UTF16PtrFromString("Environment")
	var result uintptr
	ok, _, _ := syscall.NewLazyDLL("user32.dll").NewProc("SendMessageTimeoutW").Call(0xffff, 0x001a, 0, uintptr(unsafe.Pointer(text)), 0x0002, 1000, uintptr(unsafe.Pointer(&result)))
	if ok == 0 {
		return errors.New("Windows 环境变更通知未确认")
	}
	return nil
}

func (windowsAntigravityEnv) OpenApp(path string) error {
	root := os.Getenv("SystemRoot")
	if !filepath.IsAbs(root) {
		return errors.New("找不到 Windows 系统目录")
	}
	// Request a normal shell launch; never attach a separate gateway
	// environment to the official client from the assistant process.
	cmd := exec.Command(filepath.Join(root, "explorer.exe"), path)
	if err := cmd.Start(); err != nil {
		return err
	}
	return cmd.Process.Release()
}
