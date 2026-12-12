package connect

import (
	"context"
	"crypto/aes"
	"crypto/cipher"
	"crypto/ecdh"
	"crypto/rand"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

// Construct the website side from the public request only. Browser coverage
// separately exercises the interoperable WebCrypto implementation.
func websitePacket(t *testing.T, request webRequest, reply any) string {
	t.Helper()
	raw, err := webEncoding.DecodeString(request.Public)
	if err != nil {
		t.Fatal(err)
	}
	receiver, err := ecdh.P256().NewPublicKey(raw)
	if err != nil {
		t.Fatal(err)
	}
	sender, err := ecdh.P256().GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	secret, err := sender.ECDH(receiver)
	if err != nil {
		t.Fatal(err)
	}
	key := sha256.Sum256(append(secret, request.ID...))
	block, err := aes.NewCipher(key[:])
	if err != nil {
		t.Fatal(err)
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		t.Fatal(err)
	}
	iv := make([]byte, gcm.NonceSize())
	if _, err = rand.Read(iv); err != nil {
		t.Fatal(err)
	}
	body, err := json.Marshal(reply)
	if err != nil {
		t.Fatal(err)
	}
	aad := []byte(fmt.Sprintf("usegoodai:%d:%d:%s", request.Version, request.Port, request.ID))
	pkt := gcm.Seal(append(sender.PublicKey().Bytes(), iv...), iv, body, aad)
	return webEncoding.EncodeToString(pkt)
}

func TestHandoffInvalidDoesNotConsumeAndValidOnlyOnce(t *testing.T) {
	received := make(chan []Credential, 4)
	fresh := func() *handoff {
		h, err := newHandoff("https://site.invalid", []string{"codex", "image"}, time.Minute, func(_ *handoff, v []Credential) { received <- v })
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(h.close)
		return h
	}
	h := fresh()
	other := fresh()
	if h.request.Port == other.request.Port || h.request.ID == other.request.ID || h.request.Public == other.request.Public {
		t.Fatal("launch material reused")
	}
	get := func(path string) string {
		res, err := http.Get(path)
		if err != nil {
			t.Fatal(err)
		}
		defer res.Body.Close()
		raw, err := io.ReadAll(res.Body)
		if err != nil {
			t.Fatal(err)
		}
		if res.StatusCode != 200 || res.Header.Get("Cache-Control") != "no-store" || !strings.Contains(res.Header.Get("Content-Security-Policy"), "frame-ancestors 'none'") {
			t.Fatal("unsafe GET")
		}
		return string(raw)
	}
	if !strings.Contains(get(h.start), h.dest) || strings.Contains(get(h.local+"/return"), h.request.ID) {
		t.Fatal("incorrect browser navigation page")
	}
	item := Credential{App: "codex", Key: fixtureKey, Name: "本次", Notice: "INSUFFICIENT_BALANCE"}
	reply := webReply{Version: 1, Port: h.request.Port, ID: h.request.ID, Items: []Credential{item}}
	pkt := websitePacket(t, h.request, reply)
	if strings.Contains(pkt, fixtureKey) {
		t.Fatal("raw credential")
	}
	post := func(target *handoff, path, origin, host, value string) int {
		req := httptest.NewRequest("POST", target.local+path, strings.NewReader(value))
		req.Header.Set("Origin", origin)
		if host != "" {
			req.Host = host
		}
		w := httptest.NewRecorder()
		target.ServeHTTP(w, req)
		if strings.Contains(w.Body.String(), fixtureKey) {
			return -1
		}
		return w.Code
	}
	for _, bad := range []struct{ path, origin, host, body string }{
		{"/accept", "https://site.invalid", "", pkt}, {"/accept", "", "", pkt}, {"/accept", h.local, "localhost", pkt},
		{"/wrong", h.local, "", pkt}, {"/accept?secret=bad", h.local, "", pkt}, {"/accept", h.local, "", pkt[:len(pkt)-6]},
		{"/accept", h.local, "", strings.Repeat("A", handoffMaxBytes+1)}, {"/accept", h.local, "", strings.Repeat("0", len(pkt))},
	} {
		if code := post(h, bad.path, bad.origin, bad.host, bad.body); code != 400 {
			t.Fatalf("bad transport accepted: %d", code)
		}
	}
	if post(other, "/accept", other.local, "", pkt) != 400 {
		t.Fatal("different launch accepted")
	}
	for _, change := range []func(*webReply){
		func(r *webReply) { r.Version++ }, func(r *webReply) { r.ID = other.request.ID }, func(r *webReply) { r.Port++ },
		func(r *webReply) { r.Items = nil }, func(r *webReply) { r.Items = append(r.Items, item) },
		func(r *webReply) { r.Items[0].App = "claude" }, func(r *webReply) { r.Items[0].Key = "" },
		func(r *webReply) { r.Items[0].Key = "sk-********" }, func(r *webReply) { r.Items[0].Error = "NO_GROUP" },
	} {
		r := reply
		r.Items = []Credential{item}
		change(&r)
		if post(h, "/accept", h.local, "", websitePacket(t, h.request, r)) != 400 {
			t.Fatal("bad item or envelope consumed the launch")
		}
	}
	var wg sync.WaitGroup
	var wins atomic.Int32
	for i := 0; i < 8; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if post(h, "/accept", h.local, "", pkt) == 204 {
				wins.Add(1)
			}
		}()
	}
	wg.Wait()
	if wins.Load() != 1 || post(h, "/accept", h.local, "", pkt) != 400 {
		t.Fatal("replay was not rejected")
	}
	select {
	case got := <-received:
		if len(got) != 2 || got[0] != item || got[1].App != "image" || got[1].Error != siteError("") {
			t.Fatal("wrong partial result")
		}
	case <-time.After(4 * time.Second):
		t.Fatal("no callback")
	}
	if len(received) != 0 {
		t.Fatal("replay delivered more than once")
	}
	other.close()
	if post(other, "/accept", other.local, "", pkt) != 400 {
		t.Fatal("cancelled request accepted")
	}
}

func TestHandoffExpiryAndSafeErrors(t *testing.T) {
	expired := make(chan bool, 1)
	h, err := newHandoff("https://site.invalid", []string{"codex"}, 80*time.Millisecond, func(_ *handoff, v []Credential) { expired <- v == nil })
	if err != nil {
		t.Fatal(err)
	}
	defer h.close()
	select {
	case ok := <-expired:
		if !ok {
			t.Fatal("expiry delivered credentials")
		}
	case <-time.After(2 * time.Second):
		t.Fatal("expiry callback missing")
	}
	req := httptest.NewRequest("GET", h.start, nil)
	w := httptest.NewRecorder()
	h.ServeHTTP(w, req)
	if w.Code != 400 {
		t.Fatal("expired link accepted")
	}
	reply := webReply{Version: 1, Port: h.request.Port, ID: h.request.ID, Items: []Credential{{App: "codex", Error: fixtureKey, Notice: fixtureKey}}}
	items, err := h.decode([]byte(websitePacket(t, h.request, reply)))
	if err != nil || len(items) != 1 || items[0].Error != siteError("") || items[0].Notice != "" {
		t.Fatal("unknown website errors shown verbatim")
	}
}

func TestSiteMarkerStrictVersionAndNoRedirect(t *testing.T) {
	for _, tc := range []struct {
		media, body      string
		status           int
		enabled, offline bool
	}{
		{"application/json; charset=utf-8", `{"version":1}`, 200, true, false},
		{"text/html", `{"version":1}`, 200, false, false},
		{"application/json", `{"version":2}`, 200, false, false},
		{"application/json", `{"version":"1"}`, 200, false, false},
		{"application/json", `{"version":1}` + strings.Repeat(" ", 1024), 200, false, false},
		{"application/json", `{"version":1}`, 302, false, false},
		{"application/json", "bad", 404, false, false},
		{"application/json", "bad", 503, false, true},
	} {
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.URL.Path != "/auto-connect.json" || r.Header.Get("Authorization") != "" || r.Header.Get("Cookie") != "" {
				t.Error("unexpected request")
			}
			w.Header().Set("Content-Type", tc.media)
			if tc.status == 302 {
				w.Header().Set("Location", "/wrong")
			}
			w.WriteHeader(tc.status)
			_, _ = io.WriteString(w, tc.body)
		}))
		enabled, offline := siteSupport(context.Background(), NewHTTPClient(), srv.URL)
		srv.Close()
		if enabled != tc.enabled || offline != tc.offline {
			t.Fatalf("media=%s status=%d got %v %v", tc.media, tc.status, enabled, offline)
		}
	}
}
