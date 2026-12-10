package main

import (
	"encoding/json"
	"flag"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"
)

func serveWS(h *Hub, w http.ResponseWriter, r *http.Request) {
	ws, err := upgrade(w, r)
	if err != nil {
		return
	}
	c := &Client{hub: h, ws: ws, out: make(chan []byte, 64)}
	go func() { // writer + keepalive
		t := time.NewTicker(25 * time.Second)
		defer t.Stop()
		for {
			select {
			case b, ok := <-c.out:
				if !ok {
					return
				}
				if ws.writeFrame(0x1, b) != nil {
					ws.Close()
					return
				}
			case <-t.C:
				if ws.writeFrame(0x9, nil) != nil {
					ws.Close()
					return
				}
			}
		}
	}()
	window := time.Now()
	count := 0
	for {
		msg, err := ws.ReadMessage()
		if err != nil {
			break
		}
		if time.Since(window) > time.Second {
			window, count = time.Now(), 0
		}
		if count++; count > 30 {
			break
		}
		h.handle(c, msg)
	}
	h.mu.Lock()
	h.detach(c)
	h.mu.Unlock()
	ws.Close()
	close(c.out)
}

func main() {
	addr := flag.String("addr", ":8080", "listen address")
	data := flag.String("data", "data/accounts.json", "accounts file")
	flag.Parse()
	store := OpenStore(*data)
	hub := NewHub(store)
	mux := http.NewServeMux()
	mux.HandleFunc("/ws", func(w http.ResponseWriter, r *http.Request) { serveWS(hub, w, r) })
	mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) { w.Write([]byte("ok")) })
	mux.HandleFunc("/stats", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(hub.Stats())
	})
	srv := &http.Server{Addr: *addr, Handler: mux, ReadHeaderTimeout: 10 * time.Second}
	go func() {
		sig := make(chan os.Signal, 1)
		signal.Notify(sig, syscall.SIGINT, syscall.SIGTERM)
		<-sig
		store.Flush()
		os.Exit(0)
	}()
	log.Printf("chess server listening on %s", *addr)
	log.Fatal(srv.ListenAndServe())
}
