package connect

import (
	"bytes"
	"context"
	"crypto/aes"
	"crypto/cipher"
	"crypto/ecdh"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"html/template"
	"io"
	"log"
	"mime"
	"net"
	"net/http"
	"strings"
	"sync/atomic"
	"time"
)

// A short-lived handoff belongs to one open picker. No account, refresh
// token or long-lived permission is kept. All identifying data is in memory.
const (
	handoffLifetime = 30 * time.Minute
	handoffMaxBytes = 32 << 10
	handoffVersion  = 1
)

type webRequest struct {
	Version int      `json:"v"`
	ID      string   `json:"id"`
	Port    int      `json:"port"`
	Apps    []string `json:"apps"`
	Public  string   `json:"public"`
	Expires int64    `json:"expires"`
}
type webReply struct {
	Version int          `json:"v"`
	ID      string       `json:"id"`
	Port    int          `json:"port"`
	Items   []Credential `json:"items"`
}
type handoff struct {
	request webRequest
	private *ecdh.PrivateKey
	local   string
	start   string
	dest    string
	server  *http.Server
	timer   *time.Timer
	used    atomic.Bool
	done    func(*handoff, []Credential)
}

var webEncoding = base64.RawURLEncoding

// The website's route can return a 200 HTML fallback before it is deployed.
// Check a small, static version marker ONLY for a user-requested import with
// missing keys. Never take a destination, redirect, or credentials from it.
func siteSupport(ctx context.Context, client *http.Client, site string) (enabled, offline bool) {
	ctx, cancel := context.WithTimeout(ctx, infoTimeout)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, site+"/auto-connect.json", nil)
	if err != nil || client == nil {
		return false, true
	}
	req.Header.Set("Accept", "application/json")
	req.Header.Set("Cache-Control", "no-cache")
	resp, err := client.Do(req)
	if err != nil {
		return false, true
	}
	defer resp.Body.Close()
	media, _, _ := mime.ParseMediaType(resp.Header.Get("Content-Type"))
	if resp.StatusCode != 200 || media != "application/json" {
		return false, resp.StatusCode >= 500
	}
	var data struct {
		Version int `json:"version"`
	}
	raw, err := io.ReadAll(io.LimitReader(resp.Body, 1025))
	return err == nil && len(raw) <= 1024 && json.Unmarshal(raw, &data) == nil && data.Version == handoffVersion, false
}

func newHandoff(site string, apps []string, lifetime time.Duration, done func(*handoff, []Credential)) (*handoff, error) {
	private, err := ecdh.P256().GenerateKey(rand.Reader)
	if err != nil {
		return nil, err
	}
	token := make([]byte, 32)
	if _, err = rand.Read(token); err != nil {
		return nil, err
	}
	listener, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		return nil, err
	}
	h := &handoff{private: private, done: done, local: "http://" + listener.Addr().String()}
	h.request = webRequest{Version: handoffVersion, ID: webEncoding.EncodeToString(token), Port: listener.Addr().(*net.TCPAddr).Port, Apps: apps, Public: webEncoding.EncodeToString(private.PublicKey().Bytes()), Expires: time.Now().Add(lifetime).UnixMilli()}
	packet, err := json.Marshal(h.request)
	if err != nil {
		listener.Close()
		return nil, err
	}
	h.start = h.local + "/start/" + h.request.ID
	h.dest = site + "/auto-connect#" + webEncoding.EncodeToString(packet)
	h.server = &http.Server{Handler: h, ReadHeaderTimeout: 4 * time.Second, ReadTimeout: 6 * time.Second, WriteTimeout: 6 * time.Second, IdleTimeout: 10 * time.Second, MaxHeaderBytes: 16 << 10, ErrorLog: log.New(io.Discard, "", 0)}
	h.timer = time.AfterFunc(lifetime, func() {
		if h.used.CompareAndSwap(false, true) {
			_ = h.server.Close()
			done(h, nil)
		}
	})
	go func() { _ = h.server.Serve(listener) }()
	return h, nil
}

func (h *handoff) close() {
	if h.used.CompareAndSwap(false, true) {
		h.timer.Stop()
		_ = h.server.Close()
	}
}

// Fragments never reach the HTTP request line. Strip the fragment before
// delivering the sealed packet in a same-origin POST. The site doesn't need
// a cross-site form or permission to read a loopback response.
var startPage = template.Must(template.New("start").Parse(`<!doctype html><meta charset="utf-8"><title>UseGoodAI</title>
<p>正在打开 UseGoodAI…</p><script nonce="{{.Nonce}}">location.replace({{.Dest}})</script>`))
var returnPage = template.Must(template.New("return").Parse(`<!doctype html><html lang="zh-CN" translate="no"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>UseGoodAI</title>
<style nonce="{{.Nonce}}">
body{margin:24px;font:16px/1.5 system-ui,sans-serif;color:#24394b}
p{display:inline-flex;align-items:center;gap:12px;margin:0}
.done{padding:17px 20px;border-radius:14px;background:#e9f9f3;color:#075f52;font-weight:600}
.done:before{content:"✓";font:20px/32px system-ui,sans-serif;border-radius:50%;width:32px;flex:none;background:#0f766e;color:white;text-align:center}
</style>
<p id="result">正在交给助手…</p><script nonce="{{.Nonce}}">
(async () => {
 const data=location.hash.slice(1);
 history.replaceState(null,'','/');
 const text=document.getElementById('result');
 try {
   if (!data) throw Error();
   const res=await fetch('/accept',{method:'POST',body:data,credentials:'omit',cache:'no-store',redirect:'error'});
   if(!res.ok)throw Error();
   text.className='done';
   text.textContent='已交给助手，请返回查看结果。';
 } catch {text.textContent='请返回助手重新点接入。'}
})();
</script></html>`))

func (h *handoff) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.Header().Set("Referrer-Policy", "same-origin")
	invalid := func() { http.Error(w, "请返回助手重新点接入。", http.StatusBadRequest) }
	if "http://"+r.Host != h.local || h.used.Load() || r.URL.RawQuery != "" || time.Now().UnixMilli() >= h.request.Expires {
		invalid()
		return
	}
	if r.Method == http.MethodGet {
		var page *template.Template
		switch r.URL.Path {
		case "/start/" + h.request.ID:
			page = startPage
			w.Header().Set("Referrer-Policy", "origin")
		case "/return":
			page = returnPage
		default:
			invalid()
			return
		}
		nonce := make([]byte, 16)
		if _, err := rand.Read(nonce); err != nil {
			invalid()
			return
		}
		n := webEncoding.EncodeToString(nonce)
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Content-Security-Policy", "default-src 'none'; script-src 'nonce-"+n+"'; style-src 'nonce-"+n+"'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'")
		_ = page.Execute(w, struct{ Nonce, Dest string }{n, h.dest})
		return
	}
	if r.Method != http.MethodPost || r.URL.Path != "/accept" || r.Header.Get("Origin") != h.local {
		invalid()
		return
	}
	data, err := io.ReadAll(http.MaxBytesReader(w, r.Body, handoffMaxBytes))
	if err != nil {
		invalid()
		return
	}
	items, err := h.decode(data)
	if err != nil || time.Now().UnixMilli() >= h.request.Expires || !h.used.CompareAndSwap(false, true) {
		invalid()
		return
	}
	h.timer.Stop()
	w.WriteHeader(http.StatusNoContent)
	// Allow the acknowledgement to drain before closing the listening socket.
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()
		if err := h.server.Shutdown(ctx); err != nil {
			_ = h.server.Close()
		}
		h.done(h, items)
	}()
}

func (h *handoff) decode(data []byte) ([]Credential, error) {
	bad := errors.New("交回的内容不完整")
	packet, err := webEncoding.DecodeString(string(data))
	if err != nil || len(packet) < 65+12+16 {
		return nil, bad
	}
	pub, err := ecdh.P256().NewPublicKey(packet[:65])
	if err != nil {
		return nil, bad
	}
	secret, err := h.private.ECDH(pub)
	if err != nil {
		return nil, bad
	}
	key := sha256.Sum256(append(secret, []byte(h.request.ID)...))
	block, err := aes.NewCipher(key[:])
	if err != nil {
		return nil, bad
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return nil, bad
	}
	aad := fmt.Sprintf("usegoodai:%d:%d:%s", handoffVersion, h.request.Port, h.request.ID)
	plain, err := gcm.Open(nil, packet[65:77], packet[77:], []byte(aad))
	if err != nil {
		return nil, bad
	}
	var reply webReply
	dec := json.NewDecoder(bytes.NewReader(plain))
	dec.DisallowUnknownFields()
	if dec.Decode(&reply) != nil || dec.Decode(new(any)) != io.EOF || reply.Version != handoffVersion || reply.ID != h.request.ID || reply.Port != h.request.Port || len(reply.Items) == 0 {
		return nil, bad
	}
	pending := map[string]bool{}
	for _, app := range h.request.Apps {
		pending[app] = true
	}
	for i := range reply.Items {
		item := &reply.Items[i]
		if !pending[item.App] || (item.Key == "") == (item.Error == "") {
			return nil, bad
		}
		if item.Key != "" && !keyPattern.MatchString(item.Key) {
			return nil, bad
		}
		delete(pending, item.App)
		item.Name = displayName(item.Name)
		if item.Error != "" {
			item.Error = siteError(item.Error)
		}
		if item.Notice != "" && refusalNotice(item.Notice) == "" {
			item.Notice = ""
		}
	}
	for _, app := range h.request.Apps {
		if pending[app] {
			reply.Items = append(reply.Items, Credential{App: app, Error: siteError("")})
		}
	}
	return reply.Items, nil
}

func siteError(code string) string {
	switch code {
	case "NO_GROUP":
		return "没有可用分组。"
	case "UNSUPPORTED":
		return "暂不支持。"
	case "OFFLINE":
		return "网络异常，无法获取或创建密钥。"
	case "CREATE_FAILED":
		return "创建密钥失败，请在网站查看。"
	case "NO_KEY":
		return "没有取得完整密钥。"
	}
	return "未取得密钥，请重试。"
}

func (b *QuickConnect) endWebsite() {
	if b.handoff != nil {
		b.handoff.close()
		b.handoff = nil
	}
	b.site, b.note, b.link = "", "", ""
}

func (b *QuickConnect) receive(h *handoff, items []Credential) {
	b.mu.Lock()
	if b.handoff != h {
		b.mu.Unlock()
		return
	}
	b.endWebsite()
	values := map[string]Credential{}
	for _, item := range items {
		values[item.App] = item
	}
	for i := range b.rows {
		row := &b.rows[i]
		if !row.Waiting || row.App == ToolModels {
			continue
		}
		if value, ok := values[row.App]; ok {
			b.apply(row, value, false)
		} else {
			row.Waiting = false
			row.Message = "等待已超时，请重试。"
		}
	}
	b.finishModels()
	result := b.view()
	b.mu.Unlock()
	if b.opts.Notify != nil {
		b.opts.Notify(result)
	}
}

func (b *QuickConnect) Website() QuickView {
	b.mu.Lock()
	defer b.mu.Unlock()
	apps := b.waiting()
	if len(apps) == 0 || b.site != "" {
		return b.view()
	}
	site := strings.TrimRight(b.opts.Service.BaseURL, "/")
	ready, offline := siteSupport(b.opts.Context(), b.opts.Service.Client, site)
	if ready {
		var h *handoff
		var err error
		h, err = newHandoff(site, apps, handoffLifetime, b.receive)
		if err == nil {
			b.handoff = h
			b.site = "auto"
			b.link = h.start
		}
	}
	if b.site == "" {
		b.site, b.link = "keys", site+"/keys"
		b.note = "在网站点对应的「一键导入」。没有密钥时先点「创建密钥」。"
		if offline {
			b.note = ""
			for i := range b.rows {
				row := &b.rows[i]
				if row.Waiting && row.App != ToolModels {
					row.Message = siteError("OFFLINE")
					row.Waiting = false
				}
			}
			b.finishModels()
			return b.view()
		}
	}
	if b.opts.Open != nil {
		b.opts.Open(b.link)
	}
	return b.view()
}
