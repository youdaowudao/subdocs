package connect

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"sync"
	"time"
)

// Official Antigravity App Enterprise Gateway mode, using Gemini native REST.
const AntigravityDownloadURL = "https://antigravity.google/download"

var antigravityVariables = []string{"AGY_LLM_GATEWAY_URL", "AGY_LLM_GATEWAY_API_KEY", "AGY_LLM_GATEWAY_WIRE_PROTOCOL", "AGY_LLM_GATEWAY_MODELS"}
var antigravityModelID = regexp.MustCompile(`^gemini-[a-z0-9][a-z0-9.-]*$`)

// Only models appropriate for a text/coding conversation. Don't synthesize IDs.
func AntigravityModels(ids []string) []string {
	seen := map[string]bool{}
	var models []string
	for _, id := range ids {
		id = strings.TrimPrefix(strings.TrimSpace(id), "models/")
		if !antigravityModelID.MatchString(id) || seen[id] {
			continue
		}
		excluded := false
		for _, part := range []string{"image", "embedding", "audio", "tts", "live", "robotics"} {
			if strings.Contains(id, part) {
				excluded = true
				break
			}
		}
		if excluded {
			continue
		}
		seen[id] = true
		models = append(models, id)
	}
	// Use a verified default when available; preserve provider order for the rest.
	for _, preferred := range []string{"gemini-3.8-flash", "gemini-4-hydrogen", "gemini-4-carbon", "gemini-3.1-pro-preview"} {
		for i, model := range models {
			if model == preferred {
				copy(models[1:i+1], models[:i])
				models[0] = preferred
				return models
			}
		}
	}
	return models
}

type gatewayRefusal string

func (r gatewayRefusal) Error() string {
	return strings.TrimRight(refusalNotice(string(r)), "。")
}

func ListAntigravityModels(ctx context.Context, client *http.Client, base, key string) ([]string, error) {
	ctx, cancel := context.WithTimeout(ctx, infoTimeout)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, strings.TrimRight(base, "/")+"/v1beta/models", nil)
	if err != nil {
		return nil, errors.New("无法创建模型查询请求")
	}
	req.Header.Set("Authorization", "Bearer "+key)
	req.Header.Set("Accept", "application/json")
	req.Header.Set("User-Agent", "UseGoodAI-Quick-Connect/"+Version)
	res, err := client.Do(req)
	if err != nil {
		return nil, errors.New("网络异常，暂未取得 Gemini 模型列表")
	}
	defer res.Body.Close()
	if res.StatusCode != 200 {
		if code := refusalCode(res.Body); refusalNotice(code) != "" {
			return nil, gatewayRefusal(code)
		}
		switch res.StatusCode {
		case 401, 403:
			return nil, fmt.Errorf("暂未取得 Gemini 模型列表（HTTP %d）", res.StatusCode)
		case 429:
			return nil, errors.New("模型查询暂时受限，请稍后重试")
		}
		return nil, fmt.Errorf("Gemini 模型查询失败（HTTP %d），请稍后重试", res.StatusCode)
	}
	var response struct {
		Models []struct {
			Name    string   `json:"name"`
			Methods []string `json:"supportedGenerationMethods"`
		} `json:"models"`
		Next string `json:"nextPageToken"`
	}
	if err := json.NewDecoder(io.LimitReader(res.Body, maxModelsAnswer)).Decode(&response); err != nil {
		return nil, errors.New("Gemini 模型列表返回格式异常")
	}
	// Current UseGoodAI returns the complete group list. Refuse a partial list
	// instead of silently discarding a page if the gateway behavior changes.
	if response.Next != "" {
		return nil, errors.New("Gemini 模型列表不完整，请联系客服")
	}
	var ids []string
	for _, model := range response.Models {
		if len(model.Methods) > 0 {
			ok := false
			for _, m := range model.Methods {
				if m == "generateContent" || m == "streamGenerateContent" {
					ok = true
				}
			}
			if !ok {
				continue
			}
		}
		ids = append(ids, model.Name)
	}
	models := AntigravityModels(ids)
	if len(models) == 0 {
		return nil, errors.New("当前密钥没有可用的 Gemini 编程模型，请选择 Gemini 分组")
	}
	return models, nil
}

type antigravityEnvValue struct {
	Value   string `json:"value"`
	Type    uint32 `json:"type"`
	Present bool   `json:"present"`
}
type antigravityEnvStore interface {
	Read() (map[string]antigravityEnvValue, error)
	Write(expected, target map[string]antigravityEnvValue) error
}

// Windows persists the user environment first and notifies the shell only
// after the profile transaction commits. Notification is not evidence that
// an already running terminal or App has inherited the new environment.
type antigravityEnvCompatibility interface {
	CheckCompatibility() error
}
type antigravityEnvRefresh interface {
	Refresh() error
}
type antigravityNativeOpen interface {
	OpenApp(string) error
}

var errAntigravityEnvRollback = errors.New("无法完整回退网关环境变量")

type antigravityProfile struct {
	Key      string                         `json:"key"`
	Name     string                         `json:"name,omitempty"`
	Models   []string                       `json:"models"`
	AppPath  string                         `json:"appPath,omitempty"`
	Applied  map[string]antigravityEnvValue `json:"applied,omitempty"`
	Previous map[string]antigravityEnvValue `json:"previous,omitempty"`
}

type AntigravityStatus struct {
	State       string `json:"state"`
	Key         string `json:"key,omitempty"`
	Name        string `json:"name,omitempty"`
	Models      int    `json:"models"`
	AppDetected bool   `json:"appDetected"`
	CLIDetected bool   `json:"cliDetected"`
	Issue       string `json:"issue,omitempty"`
}
type AntigravityResult struct {
	Check       KeyCheck          `json:"-"`
	Imported    bool              `json:"imported,omitempty"`
	Tone        string            `json:"tone"`
	Message     string            `json:"message"`
	Antigravity AntigravityStatus `json:"antigravity"`
	Action      string            `json:"action,omitempty"`
}

// Antigravity stores only the private user-level profile. Windows additionally
// updates its four current-user variables, never machine variables. Other
// systems launch the official App with the four variables scoped to that process.
type Antigravity struct {
	Dir, BaseURL string
	Client       *http.Client
	Store        antigravityEnvStore
	Now          func() time.Time
	mu           sync.Mutex
	launch       func(string, []string) error
}

func NewAntigravity(base string) *Antigravity {
	dir, err := os.UserConfigDir()
	if err != nil {
		dir = ""
	} else {
		dir = filepath.Join(dir, "UseGoodAI", "Antigravity")
	}
	return &Antigravity{Dir: dir, BaseURL: base, Client: NewHTTPClient(), Store: newAntigravityEnvStore(), Now: time.Now}
}
func (a *Antigravity) profilePath() string { return filepath.Join(a.Dir, "connection.json") }
func (a *Antigravity) read() (antigravityProfile, error) {
	var p antigravityProfile
	if a.Dir == "" {
		return p, errors.New("找不到当前用户配置目录")
	}
	data, err := os.ReadFile(a.profilePath())
	if err != nil {
		return p, err
	}
	if err = json.Unmarshal(data, &p); err != nil {
		return p, errors.New("原有 Antigravity 接入配置损坏")
	}
	if k, ok := NormalizeKey(p.Key); !ok || k != p.Key || len(AntigravityModels(p.Models)) != len(p.Models) {
		return p, errors.New("原有 Antigravity 接入配置无效")
	}
	return p, nil
}
func (a *Antigravity) values(p antigravityProfile) map[string]antigravityEnvValue {
	out := map[string]antigravityEnvValue{}
	for i, v := range []string{a.BaseURL, p.Key, "genai", strings.Join(p.Models, ",")} {
		if v == "" {
			continue
		}
		out[antigravityVariables[i]] = antigravityEnvValue{Value: v, Type: 1, Present: true}
	}
	return out
}
func (a *Antigravity) compatibilityIssue() string {
	if platform, ok := a.Store.(antigravityEnvCompatibility); ok {
		if err := platform.CheckCompatibility(); err != nil {
			return err.Error()
		}
	}
	return ""
}
func (a *Antigravity) refreshEnvironment() error {
	if platform, ok := a.Store.(antigravityEnvRefresh); ok {
		return platform.Refresh()
	}
	return nil
}
func (a *Antigravity) rollbackEnvironment(written, original map[string]antigravityEnvValue) error {
	if err := a.Store.Write(written, original); err != nil {
		return err
	}
	_ = a.refreshEnvironment()
	return nil
}
func (a *Antigravity) validApplied(p antigravityProfile) bool {
	expected := a.values(p)
	for _, name := range antigravityVariables {
		if p.Applied[name] != expected[name] {
			return false
		}
	}
	return true
}

// Do not combine credentials from different providers during reconfiguration
// or restore. Unrelated changes, including the model allowlist, keep the
// existing field-by-field preservation behavior.
func antigravityCredentialsChanged(p antigravityProfile, current map[string]antigravityEnvValue) bool {
	// An external full reset left no gateway credentials to mix. Allow
	// clearing the stale profile or connecting again from the empty state.
	empty := true
	for _, name := range antigravityVariables {
		if current[name].Present {
			empty = false
			break
		}
	}
	if empty {
		return false
	}
	for _, name := range antigravityVariables[:3] {
		if current[name] != p.Applied[name] {
			return true
		}
	}
	return false
}

const antigravityCredentialConflict = "接入地址、密钥或协议已被其他程序修改。为避免混用密钥，请先检查现有网关配置；助手未覆盖这些设置。"

func (a *Antigravity) Status() (status AntigravityStatus) {
	p, err := a.read()
	defer func() {
		status.CLIDetected = detectAntigravityCLI()
		if p.AppPath != "" {
			if _, err := resolveAntigravityPath(p.AppPath); err == nil {
				status.AppDetected = true
				return
			}
		}
		_, detectErr := resolveAntigravityPath("")
		status.AppDetected = detectErr == nil
	}()
	if issue := a.compatibilityIssue(); issue != "" {
		return AntigravityStatus{State: StateOther, Issue: issue}
	}
	if a.Store != nil {
		current, readErr := a.Store.Read()
		if readErr != nil {
			return AntigravityStatus{State: StateOther}
		}
		key := a.gatewayKey(current)
		if key == "" {
			if err == nil && antigravityCredentialsChanged(p, current) {
				return AntigravityStatus{State: StateOther, Issue: antigravityCredentialConflict}
			}
			return AntigravityStatus{State: StateNone}
		}
		name := ""
		if err == nil && p.Key == key {
			name = displayName(p.Name)
		}
		models := AntigravityModels(strings.Split(current[antigravityVariables[3]].Value, ","))
		return AntigravityStatus{State: StateUseGoodAI, Key: MaskKey(key), Name: name, Models: len(models)}
	}
	if err != nil {
		return AntigravityStatus{State: StateNone}
	}
	return AntigravityStatus{State: StateUseGoodAI, Key: MaskKey(p.Key), Name: displayName(p.Name), Models: len(p.Models)}
}

func (a *Antigravity) gatewayKey(current map[string]antigravityEnvValue) string {
	if strings.TrimRight(current[antigravityVariables[0]].Value, "/") != a.BaseURL || current[antigravityVariables[2]].Value != "genai" {
		return ""
	}
	if k, ok := NormalizeKey(current[antigravityVariables[1]].Value); ok {
		return k
	}
	return ""
}

func (a *Antigravity) LocalKey() string {
	if a.Store != nil {
		if values, err := a.Store.Read(); err == nil {
			return a.gatewayKey(values)
		}
	} else if p, err := a.read(); err == nil {
		return p.Key
	}
	return ""
}

func (a *Antigravity) result(tone, message string) AntigravityResult {
	return AntigravityResult{Tone: tone, Message: message, Antigravity: a.Status()}
}
func (a *Antigravity) Connect(ctx context.Context, raw, name, appPath string) AntigravityResult {
	a.mu.Lock()
	defer a.mu.Unlock()
	key, ok := NormalizeKey(raw)
	if !ok {
		r := a.result(ToneError, "请粘贴 Gemini 分组的完整 UseGoodAI API Key。配置没有改动。")
		if key == "" {
			r.Action = ActionOpenSite
		}
		return r
	}
	if a.Dir == "" {
		return a.result(ToneError, "找不到当前用户配置目录。配置没有改动。")
	}
	if issue := a.compatibilityIssue(); issue != "" {
		return a.result(ToneError, issue+" 配置没有改动。")
	}
	old, err := a.read()
	first := errors.Is(err, os.ErrNotExist)
	if err != nil {
		old = antigravityProfile{}
	}
	models, lookupErr := ListAntigravityModels(ctx, a.Client, a.BaseURL, key)
	if appPath == "" && old.AppPath != "" {
		// A previously selected location may have moved. Try the ordinary
		// locations again rather than requiring the user to reset the profile.
		appPath, _ = resolveAntigravityPath(old.AppPath)
	}
	if appPath != "" || (runtime.GOOS == "darwin" && a.Store == nil) {
		appPath, err = resolveAntigravityPath(appPath)
		if err != nil {
			return a.result(ToneError, err.Error()+"。配置没有改动。")
		}
	}
	p := antigravityProfile{Key: key, Name: displayName(name), Models: models, AppPath: appPath}
	if p.Name == "" && p.Key == old.Key {
		p.Name = old.Name
	}
	var current map[string]antigravityEnvValue
	if a.Store != nil {
		// Recheck immediately before writing, since configuration may have
		// changed during the model query.
		if issue := a.compatibilityIssue(); issue != "" {
			return a.result(ToneError, issue+" 配置没有改动。")
		}
		current, err = a.Store.Read()
		if err != nil {
			return a.result(ToneError, "无法读取当前用户环境变量。配置没有改动。")
		}
		p.Previous = map[string]antigravityEnvValue{}
		p.Applied = a.values(p)
		// Keep the first restore target as a whole, even if a later edit
		// changed just the URL. A corrupt record cannot identify a safe pair.
		ours := strings.TrimRight(current[antigravityVariables[0]].Value, "/") == a.BaseURL
		var previous map[string]antigravityEnvValue
		switch {
		case old.Key != "" && a.validApplied(old):
			previous = old.Previous
		case first && !ours:
			previous = current
		}
		if previous[antigravityVariables[1]].Value != key && strings.TrimRight(previous[antigravityVariables[0]].Value, "/") != a.BaseURL {
			for _, n := range antigravityVariables {
				p.Previous[n] = previous[n]
			}
		}
		if err = a.Store.Write(current, p.Applied); err != nil {
			if errors.Is(err, errAntigravityEnvRollback) {
				return a.result(ToneError, "环境变量写入失败，且无法完整回退。请检查当前用户环境变量后再试。")
			}
			return a.result(ToneError, "无法更新当前用户的 Antigravity 环境变量，请重试。")
		}
	}
	data, err := json.MarshalIndent(p, "", "  ")
	if err == nil {
		err = writeFileGroup([]fileChange{{path: a.profilePath(), data: append(data, '\n')}}, a.Now())
	}
	if err != nil {
		if a.Store != nil {
			if a.rollbackEnvironment(p.Applied, current) != nil {
				return a.result(ToneError, "配置保存失败，环境变量回退失败，请检查当前用户环境变量。")
			}
		}
		return a.result(ToneError, "无法保存 Antigravity 接入配置，请重试。")
	}
	result := a.result(ToneSuccess, "已保存 UseGoodAI 接入配置。")
	if result.Antigravity.State != StateUseGoodAI || a.LocalKey() != key {
		return a.result(ToneError, "Antigravity 配置读回不一致，请重新接入。")
	}
	result.Imported = true
	if lookupErr != nil {
		// An unavailable lookup is not evidence the previous rejection went away.
		result.Check.State = KeyServerError
		result.Tone = ToneWarning
		result.Message += strings.TrimRight(lookupErr.Error(), "。") + "。"
		if code, ok := lookupErr.(gatewayRefusal); ok {
			result.Check.Code = string(code)
		}
	} else {
		result.Check.State = KeyUsable
	}
	if a.Store != nil && a.refreshEnvironment() != nil {
		result.Tone = ToneWarning
		result.Message += "Windows 未确认刷新，请注销后重新登录。"
	} else {
		if result.Antigravity.AppDetected || !result.Antigravity.CLIDetected {
			result.Message += "请重新打开 Antigravity。"
		}
		if result.Antigravity.CLIDetected {
			result.Message += "请重开整个终端再运行 agy。"
		}
	}
	return result
}
func (a *Antigravity) Restore() AntigravityResult {
	a.mu.Lock()
	defer a.mu.Unlock()
	p, err := a.read()
	if os.IsNotExist(err) {
		return a.result(ToneSuccess, "没有需要恢复的 UseGoodAI Antigravity 配置。")
	}
	if err != nil {
		return a.result(ToneError, "无法读取原有配置，未改动。")
	}
	var current, target map[string]antigravityEnvValue
	if a.Store != nil {
		if !a.validApplied(p) {
			return a.result(ToneError, "本地接入记录与网关配置不一致，未恢复。")
		}
		current, err = a.Store.Read()
		if err != nil {
			return a.result(ToneError, "无法读取环境变量，未恢复。")
		}
		if antigravityCredentialsChanged(p, current) {
			return a.result(ToneError, antigravityCredentialConflict)
		}
		target = map[string]antigravityEnvValue{}
		for _, n := range antigravityVariables {
			target[n] = current[n]
			if current[n] == p.Applied[n] {
				target[n] = p.Previous[n]
			}
		}
		if err = a.Store.Write(current, target); err != nil {
			if errors.Is(err, errAntigravityEnvRollback) {
				return a.result(ToneError, "恢复环境变量失败，且无法完整回退。请检查当前用户环境变量。")
			}
			return a.result(ToneError, "恢复环境变量失败，请重试。")
		}
	}
	if err = os.Remove(a.profilePath()); err != nil {
		if a.Store != nil {
			if a.rollbackEnvironment(target, current) != nil {
				return a.result(ToneError, "恢复记录删除失败，环境变量回退也失败，请检查当前用户环境变量。")
			}
		}
		return a.result(ToneError, "恢复配置失败，请重试。")
	}
	if a.Store != nil {
		message := "已撤销本助手写入的接入配置，并保留外部修改。"
		if err := a.refreshEnvironment(); err != nil {
			return a.result(ToneWarning, message+"未能确认 Windows 已刷新用户环境，请注销 Windows 账户后重新登录。")
		}
		return a.result(ToneSuccess, message+"彻底退出 App 或关闭整个终端程序，再从原来的入口打开。")
	}
	return a.result(ToneSuccess, "已撤销本助手写入的接入配置。彻底退出 Antigravity 后，用原来的软件入口打开即可。")
}
func (a *Antigravity) Open(appPath string) AntigravityResult {
	a.mu.Lock()
	defer a.mu.Unlock()
	p, err := a.read()
	if err != nil {
		return a.result(ToneError, "尚未保存接入配置，请先连接 Antigravity。")
	}
	if appPath == "" {
		appPath, _ = resolveAntigravityPath(p.AppPath)
	}
	appPath, err = resolveAntigravityPath(appPath)
	if err != nil {
		return a.result(ToneError, err.Error())
	}
	if platform, ok := a.Store.(antigravityNativeOpen); ok && a.launch == nil {
		status := a.Status()
		if status.State != StateUseGoodAI {
			message := "保存的接入配置与当前 Windows 环境不一致，请先检查配置。"
			if status.Issue != "" {
				message = status.Issue
			}
			return a.result(ToneError, message)
		}
		if err := a.refreshEnvironment(); err != nil {
			return a.result(ToneWarning, "接入配置已保存，但未确认 Windows 已刷新用户环境。请注销后重新登录，再从原入口打开。")
		}
		if err := platform.OpenApp(appPath); err != nil {
			return a.result(ToneError, "没能通过 Windows 打开 Antigravity。请从开始菜单或桌面重新打开。")
		}
		return a.result(ToneSuccess, "已请求 Windows 打开 Antigravity。新建对话发送“测试”；若已有窗口，请彻底退出后重开。")
	}
	env := os.Environ()
	values := a.values(p)
	var launchEnv []string
	for _, entry := range env {
		name, _, _ := strings.Cut(entry, "=")
		if _, own := values[strings.ToUpper(name)]; !own {
			launchEnv = append(launchEnv, entry)
		}
	}
	for _, name := range antigravityVariables {
		if values[name].Present {
			launchEnv = append(launchEnv, name+"="+values[name].Value)
		}
	}
	launch := a.launch
	if launch == nil {
		launch = launchAntigravity
	}
	if err = launch(appPath, launchEnv); err != nil {
		return a.result(ToneError, "没能打开 Antigravity。请确认官方 App 已安装并完全退出后重试。")
	}
	return a.result(ToneSuccess, "已请求打开 Antigravity。新建对话发送“测试”；若已有窗口未退出，请彻底退出后再打开。")
}
