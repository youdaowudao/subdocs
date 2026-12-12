package connect

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"time"
)

// KeyState is the outcome of GET /v1/usage for one key.
type KeyState int

const (
	KeyUsable KeyState = iota
	KeyNoBalance
	// KeyRejected means access was refused. Use Code to distinguish the reason.
	KeyRejected
	// KeyDisabled is a 200 answer for a key the gateway refuses: isValid
	// false, or an expired or used-up key (see keyEnded).
	KeyDisabled
	// KeyTimeout: the server did not answer within usageTimeout (the
	// connection or the answer was too slow).
	KeyTimeout
	// KeyOffline: no connection at all (no network, DNS failure, refused,
	// reset, TLS failure, a proxy or firewall in the way).
	KeyOffline
	// KeyServerError: the server answered, but not with the documented
	// answer (5xx, 404, 429, a redirect or a page that is not JSON).
	KeyServerError
	// KeyClockWrong: the certificate looked expired or not yet valid. The
	// site's certificates renew themselves, so on a customer's computer
	// this mostly means its clock is wrong; the message also covers a
	// certificate that really expired, such as one a proxy put in (Windows PowerShell shows the same
	// failure as "未能为 SSL/TLS 安全通道建立信任关系").
	KeyClockWrong
	// KeyUntrusted: the certificate chain is not trusted: a proxy or
	// security software intercepting HTTPS, or a stripped root store.
	KeyUntrusted
)

// KeyCheck carries the remaining balance in USD when the server sent one,
// and the HTTP status for KeyServerError.
type KeyCheck struct {
	State        KeyState
	Remaining    float64
	HasRemaining bool
	StatusCode   int
	Code         string
}

const (
	usagePath      = "/v1/usage"
	usageTimeout   = 10 * time.Second
	maxUsageAnswer = 4 << 20
)

// NewHTTPClient never follows redirects, so the key only goes to BaseURL.
func NewHTTPClient() *http.Client {
	return &http.Client{
		Timeout: usageTimeout,
		CheckRedirect: func(*http.Request, []*http.Request) error {
			return http.ErrUseLastResponse
		},
	}
}

// CheckKey asks the usage endpoint under baseURL about key. Production code
// always passes BaseURL; tests pass a local fake server.
func CheckKey(ctx context.Context, client *http.Client, baseURL, key string) KeyCheck {
	ctx, cancel := context.WithTimeout(ctx, usageTimeout)
	defer cancel()
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, baseURL+usagePath, nil)
	if err != nil {
		return KeyCheck{State: KeyOffline}
	}
	request.Header.Set("Authorization", "Bearer "+key)
	request.Header.Set("Accept", "application/json")
	request.Header.Set("User-Agent", "UseGoodAI-Quick-Connect/"+Version)
	response, err := client.Do(request)
	if err != nil {
		return networkFailure(err)
	}
	defer response.Body.Close()

	if response.StatusCode != http.StatusOK {
		result := KeyCheck{State: KeyServerError, StatusCode: response.StatusCode}
		switch response.StatusCode {
		case http.StatusForbidden, http.StatusUnauthorized, http.StatusTooManyRequests:
			result.Code = refusalCode(response.Body)
			if response.StatusCode != http.StatusTooManyRequests || refusalNotice(result.Code) != "" {
				result.State = KeyRejected
			}
		}
		return result
	}
	var answer struct {
		IsValid   *bool           `json:"isValid"`
		Status    string          `json:"status"`
		ExpiresAt json.RawMessage `json:"expires_at"`
		Remaining *float64        `json:"remaining"`
	}
	if err := json.NewDecoder(io.LimitReader(response.Body, maxUsageAnswer)).Decode(&answer); err != nil {
		if isTimeout(err) {
			return KeyCheck{State: KeyTimeout}
		}
		return KeyCheck{State: KeyServerError, StatusCode: response.StatusCode}
	}
	if answer.IsValid == nil {
		return KeyCheck{State: KeyServerError, StatusCode: response.StatusCode}
	}
	if !*answer.IsValid || keyEnded(answer.Status, answer.ExpiresAt, time.Now()) {
		code := "API_KEY_DISABLED"
		if answer.Status == "quota_exhausted" {
			code = "API_KEY_QUOTA_EXHAUSTED"
		} else if keyEnded(answer.Status, answer.ExpiresAt, time.Now()) {
			code = "API_KEY_EXPIRED"
		}
		return KeyCheck{State: KeyDisabled, Code: code}
	}
	if answer.Remaining == nil {
		// Some subscriptions do not report a balance; that is still usable.
		return KeyCheck{State: KeyUsable}
	}
	check := KeyCheck{State: KeyUsable, Remaining: *answer.Remaining, HasRemaining: true}
	if *answer.Remaining <= 0 {
		check.State = KeyNoBalance
	}
	return check
}

// keyEnded catches keys the gateway refuses although /v1/usage, which skips
// billing checks, still answers isValid true: a quota_limited key whose
// status is expired or quota_exhausted, or whose expires_at has passed while
// the status still says active (the status does not change when the date
// passes).
func keyEnded(status string, expiresAt json.RawMessage, now time.Time) bool {
	if status == "expired" || status == "quota_exhausted" {
		return true
	}
	var text string
	if json.Unmarshal(expiresAt, &text) != nil || text == "" {
		return false
	}
	expires, err := time.Parse(time.RFC3339Nano, text)
	return err == nil && now.After(expires)
}

// networkFailure tells a slow server (timeout) from no connection at all.
func networkFailure(err error) KeyCheck {
	if isTimeout(err) {
		return KeyCheck{State: KeyTimeout}
	}
	if state, ok := certificateFailure(err); ok {
		return KeyCheck{State: state}
	}
	return KeyCheck{State: KeyOffline}
}

// certificateFailure tells a wrong clock and an untrusted certificate apart
// from a plain network failure.
func certificateFailure(err error) (KeyState, bool) {
	var invalid x509.CertificateInvalidError
	if errors.As(err, &invalid) && invalid.Reason == x509.Expired {
		return KeyClockWrong, true
	}
	var unknown x509.UnknownAuthorityError
	var hostname x509.HostnameError
	var verification *tls.CertificateVerificationError
	if errors.As(err, &unknown) || errors.As(err, &hostname) || errors.As(err, &invalid) || errors.As(err, &verification) {
		return KeyUntrusted, true
	}
	return 0, false
}

// Never display arbitrary gateway text. In particular it can contain a key.
func refusalCode(body io.Reader) string {
	var reply struct {
		Code  string `json:"code"`
		Error struct {
			Code string `json:"code"`
			Type string `json:"type"`
		} `json:"error"`
	}
	if json.NewDecoder(io.LimitReader(body, 64<<10)).Decode(&reply) != nil {
		return ""
	}
	for _, code := range []string{reply.Code, reply.Error.Code, reply.Error.Type} {
		if refusalNotice(code) != "" {
			return code
		}
	}
	return ""
}

func refusalNotice(code string) string {
	switch code {
	case "INSUFFICIENT_BALANCE":
		return MessageNoBalance
	case "API_KEY_QUOTA_EXHAUSTED", "QUOTA_EXHAUSTED", "insufficient_quota":
		return "密钥额度已用完。"
	case "ACCESS_DENIED":
		return "当前 IP 不在密钥允许的范围内。"
	case "INVALID_API_KEY":
		return "密钥不存在或已删除。"
	case "API_KEY_DISABLED":
		return MessageDisabled
	case "API_KEY_EXPIRED":
		return "密钥已过期。"
	}
	return ""
}

func (k KeyCheck) notice() string {
	if msg := refusalNotice(k.Code); msg != "" {
		return msg
	}
	switch k.State {
	case KeyRejected:
		return MessageRejected
	case KeyDisabled:
		return MessageDisabled
	case KeyNoBalance:
		return MessageNoBalance
	case KeyTimeout:
		return MessageTimeout
	case KeyOffline:
		return MessageOffline
	case KeyServerError:
		return fmt.Sprintf(MessageServerError, serverProblem(k.StatusCode))
	case KeyClockWrong:
		return "证书时间异常，请检查电脑的日期和时间。"
	case KeyUntrusted:
		return "无法验证服务器的安全证书。"
	}
	return ""
}

// Connectivity information is optional. The local write has no dependency
// on a successful reply. Keep a stalled network from holding up the batch.
const infoTimeout = 2500 * time.Millisecond

func (s *Service) keyInfo(ctx context.Context, key string) KeyCheck {
	if s.Client == nil || s.BaseURL == "" {
		return KeyCheck{State: KeyOffline}
	}
	ctx, cancel := context.WithTimeout(ctx, infoTimeout)
	defer cancel()
	result := CheckKey(ctx, s.Client, s.BaseURL, key)
	s.noteKeyStatus(key, result)
	return result
}

func (s *Service) noteKeyStatus(key string, result KeyCheck) {
	switch result.Code {
	case "INVALID_API_KEY", "API_KEY_DISABLED", "API_KEY_EXPIRED":
		s.rejected.Store(keyHash(key), true)
	default:
		if result.State == KeyUsable || result.State == KeyNoBalance || result.Code == "API_KEY_QUOTA_EXHAUSTED" {
			s.rejected.Delete(keyHash(key))
		}
	}
}

func (s *Service) reusable(key string) string {
	key = fullKey(key)
	if key != "" {
		if _, bad := s.rejected.Load(keyHash(key)); bad {
			return ""
		}
	}
	return key
}

func isTimeout(err error) bool {
	if errors.Is(err, context.DeadlineExceeded) {
		return true
	}
	var netError net.Error
	return errors.As(err, &netError) && netError.Timeout()
}
