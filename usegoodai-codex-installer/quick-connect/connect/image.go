package connect

import (
	"context"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"time"
)

// The image tool (usegoodai-imagines-tool) is its own project. The assistant
// carries one of its released programs and runs "install" with the key on
// standard input, exactly as a customer would type it. These names mirror the
// files that program writes. For existing installations only the dedicated
// credential and its source marker are changed.
const (
	imageToolDirectory = "usegoodai-imagines-tool"
	imageManagedBy     = "usegoodai-imagines-tool"
	imageManifestName  = "install-manifest.json"
	imageKeyName       = "api-key"
	imageKeySourceName = "key-source"
	imageKeyFromAuth   = "auth-json"
	imageDedicated     = "dedicated-image-key"
	// ImageModelPrefix marks the models the image tool calls.
	ImageModelPrefix = "gpt-image"
)

// Image card states.
const (
	ImageNone      = "none"      // not installed
	ImageReady     = "ready"     // installed with a key
	ImageNoKey     = "nokey"     // installed, key missing
	ImageOutdated  = "outdated"  // installed, older than the bundled program
	ImageRepair    = "repair"    // managed installation missing its executable
	ImageUnmanaged = "unmanaged" // files present that the tool cannot vouch for
)

// ImageStatus is what the image card shows. Key is masked.
type ImageStatus struct {
	State           string `json:"state"`
	Version         string `json:"version,omitempty"`
	Bundled         string `json:"bundled,omitempty"`
	Key             string `json:"key,omitempty"`
	Name            string `json:"name,omitempty"`
	Shared          bool   `json:"shared,omitempty"`
	UpdateAvailable bool   `json:"updateAvailable,omitempty"`
}

// ImageCodexHome is where the image tool installs: CODEX_HOME when set, as
// the tool itself decides, else ~/.codex.
func ImageCodexHome() (string, error) {
	if configured := strings.TrimSpace(os.Getenv("CODEX_HOME")); configured != "" {
		return filepath.Clean(configured), nil
	}
	return CodexHome()
}

func imageProgram(dir string) string {
	name := imageToolDirectory
	if runtime.GOOS == "windows" {
		name += ".exe"
	}
	return filepath.Join(dir, name)
}

// ReadImageStatus inspects the installed image tool under codexHome.
// bundled is the version the assistant carries ("" when it carries none).
func ReadImageStatus(codexHome, bundled string) (ImageStatus, string) {
	status := ImageStatus{State: ImageNone, Bundled: bundled}
	if codexHome == "" {
		return status, ""
	}
	toolDir := filepath.Join(codexHome, "tools", imageToolDirectory)
	data, err := os.ReadFile(filepath.Join(toolDir, imageManifestName))
	if errors.Is(err, os.ErrNotExist) {
		return status, ""
	}
	var manifest struct {
		ManagedBy string `json:"managed_by"`
		Version   string `json:"version"`
	}
	if err != nil || json.Unmarshal(data, &manifest) != nil || manifest.ManagedBy != imageManagedBy {
		status.State = ImageUnmanaged
		return status, ""
	}
	status.Version = strings.TrimPrefix(strings.TrimSpace(manifest.Version), "V")
	status.UpdateAvailable = bundled != "" && versionLess(status.Version, bundled)

	key := ""
	source, _ := os.ReadFile(filepath.Join(toolDir, imageKeySourceName))
	if strings.TrimSpace(string(source)) == imageKeyFromAuth {
		var auth struct {
			Key string `json:"OPENAI_API_KEY"`
		}
		authData, _ := os.ReadFile(filepath.Join(codexHome, "auth.json"))
		if json.Unmarshal(authData, &auth) == nil {
			key = strings.TrimSpace(auth.Key)
		}
		status.Shared = true
	} else {
		keyData, _ := os.ReadFile(filepath.Join(toolDir, imageKeyName))
		key = strings.TrimSpace(string(keyData))
	}

	switch {
	case !fileExists(imageProgram(toolDir)):
		status.State = ImageRepair
	case key == "":
		status.State = ImageNoKey
	case bundled != "" && versionLess(status.Version, bundled):
		status.State = ImageOutdated
	default:
		status.State = ImageReady
	}
	if key != "" {
		status.Key = MaskKey(key)
	}
	return status, key
}

// versionLess compares dotted numbers such as 0.8.1 and 0.8.2.
func versionLess(a, b string) bool {
	as, bs := strings.Split(strings.TrimPrefix(a, "V"), "."), strings.Split(strings.TrimPrefix(b, "V"), ".")
	for i := 0; i < len(as) || i < len(bs); i++ {
		var x, y int
		if i < len(as) {
			x, _ = strconv.Atoi(as[i])
		}
		if i < len(bs) {
			y, _ = strconv.Atoi(bs[i])
		}
		if x != y {
			return x < y
		}
	}
	return false
}

// ImageInstaller runs the bundled image tool's "install" with key.
type ImageInstaller interface {
	// Version is the bundled program's version, "" when none is bundled.
	Version() string
	Install(ctx context.Context, codexHome, key string) error
	Update(ctx context.Context, codexHome string) error
}

// Messages for the image tool.
const (
	MessageImageEmpty        = "现在导入的是生图工具的 Key。到 UseGoodAI 网站「API 密钥」页或首页「快速开始」，选一个画图分组的密钥，点「一键导入」；也可以复制密钥粘贴到上面。"
	MessageImageNotBundled   = "这个版本的助手没有内置生图工具，请下载新版助手。"
	MessageImageInstalled    = "生图工具已装好。"
	MessageImageNotInstalled = "还没有安装生图工具，请先点「安装生图工具」。"
	MessageImageUpdated      = "生图工具已更新到 V%s，已有密钥保持不变，不需要重新输入。重新打开 Codex 后新建任务即可使用。"
	MessageImageUpdatedNoKey = "生图工具已更新到 V%s，无需填写 Key 即可完成升级。暂未配置画图密钥，之后到网站选画图分组的密钥点「一键导入」。"
)

// UpdateImage upgrades files without validating or replacing credentials.
// A missing, expired or zero-balance key never prevents a software update.
func (s *Service) UpdateImage(ctx context.Context) Result {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.Image == nil || s.Image.Version() == "" {
		return s.result(ToneError, MessageImageNotBundled)
	}
	status, _ := ReadImageStatus(s.ImageHome, s.Image.Version())
	if status.State == ImageNone {
		result := s.result(ToneError, MessageImageNotInstalled)
		result.Action = ActionOpenSite
		return result
	}
	if status.State == ImageUnmanaged {
		return s.result(ToneError, "无法确认现有生图文件的版本，未改动原有文件。")
	}
	if versionLess(s.Image.Version(), status.Version) {
		return s.result(ToneSuccess, fmt.Sprintf("已安装较新的生图工具 V%s，保留当前版本，不降级。", status.Version))
	}
	if err := s.Image.Update(ctx, s.ImageHome); err != nil {
		return s.result(ToneError, "更新生图工具失败："+strings.TrimRight(err.Error(), "。.")+"。原有文件没有改动，可以重试。")
	}
	result := s.result(ToneSuccess, fmt.Sprintf(MessageImageUpdated, s.Image.Version()))
	if result.Image.State == ImageNoKey {
		result.Tone, result.Message = ToneWarning, fmt.Sprintf(MessageImageUpdatedNoKey, s.Image.Version())
	}
	return result
}

// ImageStatus reads the image card.
func (s *Service) ImageStatus() ImageStatus {
	version := ""
	if s.Image != nil {
		version = s.Image.Version()
	}
	status, key := ReadImageStatus(s.ImageHome, version)
	if key != "" && !status.Shared {
		status.Name = lookupName(s.NamesFile, key)
	}
	return status
}

// InstallImage only runs the installer the first time. Changing keys must
// preserve the installed version, history and the separate Codex login.
func (s *Service) InstallImage(ctx context.Context, raw, name string) Result {
	s.mu.Lock()
	defer s.mu.Unlock()

	key, ok := NormalizeKey(raw)
	if !ok {
		if key == "" {
			result := s.result(ToneError, MessageImageEmpty)
			result.Action = ActionOpenSite
			return result
		}
		return s.result(ToneError, MessageBadFormat)
	}
	if s.Image == nil || s.Image.Version() == "" {
		return s.result(ToneError, MessageImageNotBundled)
	}
	if s.ImageHome == "" {
		return s.result(ToneError, "找不到当前用户的文件夹。")
	}
	status, _ := ReadImageStatus(s.ImageHome, s.Image.Version())
	var err error
	switch status.State {
	case ImageNone:
		err = s.Image.Install(ctx, s.ImageHome, key)
	case ImageRepair:
		if versionLess(s.Image.Version(), status.Version) {
			return s.result(ToneError, "生图程序缺失，请下载最新助手修复。")
		}
		// Repair only missing executables. A normal key change never runs
		// the installer. The upgrade path preserves history and the old key.
		if err = s.Image.Update(ctx, s.ImageHome); err == nil {
			if !fileExists(imageProgram(filepath.Join(s.ImageHome, "tools", imageToolDirectory))) {
				return s.result(ToneError, "未找到修复后的生图程序。")
			}
			err = writeImageKey(s.ImageHome, key, s.Now())
		}
	case ImageUnmanaged:
		return s.result(ToneError, "无法读取生图工具的安装记录。")
	default:
		err = writeImageKey(s.ImageHome, key, s.Now())
	}
	if err != nil {
		return s.result(ToneError, "写入生图工具失败："+strings.TrimRight(strings.ReplaceAll(err.Error(), key, "***"), "。.")+"。")
	}
	installed, got := ReadImageStatus(s.ImageHome, s.Image.Version())
	if got != key || installed.Shared || (installed.State != ImageReady && installed.State != ImageOutdated) {
		return s.result(ToneError, "未读到刚写入的画图密钥。")
	}
	if name != "" {
		_ = rememberName(s.NamesFile, key, name)
	}
	if note := s.keyInfo(ctx, key).notice(); note != "" {
		return s.imported(ToneWarning, note)
	}
	if status.State == ImageNone {
		return s.imported(ToneSuccess, MessageImageInstalled)
	}
	return s.imported(ToneSuccess, "画图密钥已更新。")
}

func writeImageKey(home, key string, now time.Time) error {
	directory := filepath.Join(home, "tools", imageToolDirectory)
	changes := []fileChange{{path: filepath.Join(directory, imageKeyName), data: []byte(key)}}
	path := filepath.Join(directory, imageKeySourceName)
	source, err := os.ReadFile(path)
	if err != nil && !errors.Is(err, os.ErrNotExist) {
		return err
	}
	if string(source) != imageDedicated {
		manifestPath := filepath.Join(directory, imageManifestName)
		manifest, _, err := readJSONObject(manifestPath)
		if err != nil {
			return err
		}
		if manifest.getString("managed_by") != imageManagedBy {
			return errors.New("无法识别生图工具的安装记录")
		}
		files := newJSONObject()
		if data, ok := manifest.get("files"); ok {
			files, err = parseJSONObject(data)
			if err != nil {
				return errors.New("生图工具安装清单损坏")
			}
		}
		if err := files.set("tool/"+imageKeySourceName, fmt.Sprintf("%x", sha256.Sum256([]byte(imageDedicated)))); err != nil {
			return err
		}
		filesData, err := files.encode()
		if err != nil {
			return err
		}
		if err := manifest.set("files", json.RawMessage(filesData)); err != nil {
			return err
		}
		data, err := manifest.encode()
		if err != nil {
			return err
		}
		changes = append(changes, fileChange{path: path, data: []byte(imageDedicated)}, fileChange{path: manifestPath, data: data})
	}
	return writeFileGroup(changes, now)
}
