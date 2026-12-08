package main

import (
	"context"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"sync/atomic"
	"time"
)

func main() {
	if len(os.Args) != 4 {
		log.Fatal("usage: listener evidence-directory timeout port")
	}
	directory := os.Args[1]
	timeout, err := time.ParseDuration(os.Args[2])
	if err != nil || timeout <= 0 {
		log.Fatal("invalid listener timeout")
	}
	listener, err := net.Listen("tcp4", net.JoinHostPort("127.0.0.1", os.Args[3]))
	if err != nil {
		log.Fatal(err)
	}
	defer listener.Close()

	received := make(chan struct{}, 1)
	var accepted atomic.Bool
	mux := http.NewServeMux()
	mux.HandleFunc("GET /callback", func(w http.ResponseWriter, r *http.Request) {
		query := r.URL.Query()
		if query.Get("code") != "synthetic-code" || query.Get("state") != "synthetic-state" {
			http.Error(w, "Invalid test callback", http.StatusBadRequest)
			return
		}
		if !accepted.CompareAndSwap(false, true) {
			http.Error(w, "Already received", http.StatusGone)
			return
		}
		defer func() { received <- struct{}{} }()
		w.Header().Set("Cache-Control", "no-store")
		if err := os.WriteFile(filepath.Join(directory, "received"), []byte("valid callback\n"), 0600); err != nil {
			http.Error(w, "Could not save evidence", http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		fmt.Fprint(w, "<!doctype html><title>Loopback callback received</title><h1>Loopback callback received</h1>")
	})
	server := http.Server{Handler: mux, ReadHeaderTimeout: 3 * time.Second, WriteTimeout: 3 * time.Second}
	if err := os.WriteFile(filepath.Join(directory, "address"), []byte(listener.Addr().String()), 0600); err != nil {
		log.Fatal(err)
	}
	serveError := make(chan error, 1)
	go func() { serveError <- server.Serve(listener) }()
	timer := time.NewTimer(timeout)
	defer timer.Stop()
	reason := "callback"
	select {
	case <-received:
	case <-timer.C:
		reason = "timeout"
	case err := <-serveError:
		log.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 4*time.Second)
	defer cancel()
	if err := server.Shutdown(ctx); err != nil {
		log.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(directory, "closed"), []byte(reason), 0600); err != nil {
		log.Fatal(err)
	}
	fmt.Println(reason)
}
