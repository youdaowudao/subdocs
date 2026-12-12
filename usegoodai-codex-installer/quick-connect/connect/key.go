package connect

import (
	"regexp"
	"strings"
)

// The site accepts generated keys and custom keys of at least 16 ASCII
// characters. Only use this rule for an explicit import or a known source.
var keyPattern = regexp.MustCompile(`^[A-Za-z0-9_-]{16,128}$`)

// NormalizeKey trims surrounding whitespace and reports whether the result is
// a well-formed UseGoodAI key.
func NormalizeKey(raw string) (string, bool) {
	key := strings.TrimSpace(raw)
	return key, keyPattern.MatchString(key)
}

// MaskKey keeps the first 12 and last 8 characters, matching the website.
// Short keys keep less so that the middle is never fully shown.
func MaskKey(key string) string {
	switch {
	case len(key) >= 24:
		return key[:12] + "****" + key[len(key)-8:]
	case len(key) >= 8:
		return key[:3] + "****" + key[len(key)-4:]
	default:
		return "sk-****"
	}
}
