package connect

import (
	"encoding/json"
	"net/url"
	"os"
	"path/filepath"
	"strings"

	"github.com/BurntSushi/toml"
)

// Status states shown on the Codex card.
const (
	StateUseGoodAI = "usegoodai"
	StateNone      = "none"
	StateOther     = "other"
)

// Status is what the Codex card shows. Key is already masked; Name is the
// name the key was imported with, when known.
type Status struct {
	State string `json:"state"`
	Key   string `json:"key"`
	Name  string `json:"name,omitempty"`
	// AppInstalled: the ChatGPT/Codex app seems to be on this computer (see
	// CodexAppDetected); the window offers the download when it is not.
	AppInstalled bool `json:"appInstalled"`
}

// ReadStatus reports UseGoodAI when the selected provider points at
// api.usegoodai.com, "none" when Codex has no provider and no login, and
// "other" for an official login or any other service.
func ReadStatus(codexHome string) Status {
	status, _ := readStatus(codexHome)
	return status
}

// readStatus also returns the full UseGoodAI key, for looking up its name.
func readStatus(codexHome string) (Status, string) {
	authData, _ := os.ReadFile(filepath.Join(codexHome, "auth.json"))
	configData, err := os.ReadFile(filepath.Join(codexHome, "config.toml"))
	if err != nil {
		if len(strings.TrimSpace(string(authData))) == 0 {
			return Status{State: StateNone}, ""
		}
		return Status{State: StateOther}, ""
	}
	var config struct {
		ModelProvider string `toml:"model_provider"`
		Profile       string `toml:"profile"`
		Login         string `toml:"forced_login_method"`
		Store         string `toml:"cli_auth_credentials_store"`
		Profiles      map[string]struct {
			ModelProvider string `toml:"model_provider"`
		} `toml:"profiles"`
		ModelProviders map[string]struct {
			BaseURL string `toml:"base_url"`
		} `toml:"model_providers"`
	}
	if _, err := toml.Decode(strings.TrimPrefix(string(configData), "\ufeff"), &config); err != nil {
		return Status{State: StateOther}, ""
	}
	if provider, ok := config.ModelProviders[config.ModelProvider]; ok && isUseGoodAI(provider.BaseURL) {
		var auth struct {
			Key string `json:"OPENAI_API_KEY"`
		}
		status := Status{State: StateUseGoodAI}
		if json.Unmarshal(authData, &auth) == nil && auth.Key != "" {
			status.Key = MaskKey(auth.Key)
		}
		// A complete key for our root provider is still useful for repair.
		// These overrides are already removed by ConfigFor on import.
		profile, defined := config.Profiles[config.Profile]
		if config.Profile != "" && (!defined || profile.ModelProvider != "" && profile.ModelProvider != config.ModelProvider) ||
			config.Login == "chatgpt" || config.Store != "" && config.Store != "file" {
			return Status{State: StateOther}, auth.Key
		}
		return status, auth.Key
	}
	if config.ModelProvider == "" && len(config.ModelProviders) == 0 && len(strings.TrimSpace(string(authData))) == 0 {
		return Status{State: StateNone}, ""
	}
	return Status{State: StateOther}, ""
}

func isUseGoodAI(address string) bool {
	parsed, err := url.Parse(strings.TrimSpace(address))
	official, _ := url.Parse(BaseURL)
	return err == nil && parsed.User == nil && parsed.Scheme == official.Scheme && strings.EqualFold(parsed.Host, official.Host)
}
