package main

// Minimal RFC 6455 WebSocket server (text frames only), standard library only.

import (
	"bufio"
	"crypto/sha1"
	"encoding/base64"
	"encoding/binary"
	"errors"
	"io"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"
)

const wsGUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
const maxFrame = 64 * 1024

type wsConn struct {
	c      net.Conn
	r      *bufio.Reader
	wmu    sync.Mutex
	closed bool
}

func upgrade(w http.ResponseWriter, r *http.Request) (*wsConn, error) {
	if !strings.EqualFold(r.Header.Get("Upgrade"), "websocket") || !strings.Contains(strings.ToLower(r.Header.Get("Connection")), "upgrade") {
		http.Error(w, "websocket required", http.StatusBadRequest)
		return nil, errors.New("not a websocket request")
	}
	key := r.Header.Get("Sec-WebSocket-Key")
	if key == "" {
		http.Error(w, "bad key", http.StatusBadRequest)
		return nil, errors.New("no key")
	}
	hj, ok := w.(http.Hijacker)
	if !ok {
		http.Error(w, "no hijack", http.StatusInternalServerError)
		return nil, errors.New("no hijack")
	}
	conn, buf, err := hj.Hijack()
	if err != nil {
		return nil, err
	}
	sum := sha1.Sum([]byte(key + wsGUID))
	acc := base64.StdEncoding.EncodeToString(sum[:])
	resp := "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + acc + "\r\n\r\n"
	if _, err := conn.Write([]byte(resp)); err != nil {
		conn.Close()
		return nil, err
	}
	return &wsConn{c: conn, r: buf.Reader}, nil
}

func (w *wsConn) writeFrame(op byte, payload []byte) error {
	w.wmu.Lock()
	defer w.wmu.Unlock()
	if w.closed {
		return errors.New("closed")
	}
	hdr := []byte{0x80 | op}
	n := len(payload)
	switch {
	case n < 126:
		hdr = append(hdr, byte(n))
	case n < 65536:
		hdr = append(hdr, 126, byte(n>>8), byte(n))
	default:
		hdr = append(hdr, 127, 0, 0, 0, 0, byte(n>>24), byte(n>>16), byte(n>>8), byte(n))
	}
	w.c.SetWriteDeadline(time.Now().Add(10 * time.Second))
	if _, err := w.c.Write(append(hdr, payload...)); err != nil {
		return err
	}
	return nil
}

func (w *wsConn) Close() {
	w.wmu.Lock()
	if !w.closed {
		w.closed = true
		w.c.Close()
	}
	w.wmu.Unlock()
}

// ReadMessage returns the next text/binary message, answering pings itself.
func (w *wsConn) ReadMessage() ([]byte, error) {
	var msg []byte
	for {
		w.c.SetReadDeadline(time.Now().Add(70 * time.Second))
		var h [2]byte
		if _, err := io.ReadFull(w.r, h[:]); err != nil {
			return nil, err
		}
		fin := h[0]&0x80 != 0
		op := h[0] & 0x0F
		masked := h[1]&0x80 != 0
		n := uint64(h[1] & 0x7F)
		if n == 126 {
			var b [2]byte
			if _, err := io.ReadFull(w.r, b[:]); err != nil {
				return nil, err
			}
			n = uint64(binary.BigEndian.Uint16(b[:]))
		} else if n == 127 {
			var b [8]byte
			if _, err := io.ReadFull(w.r, b[:]); err != nil {
				return nil, err
			}
			n = binary.BigEndian.Uint64(b[:])
		}
		if n > maxFrame || uint64(len(msg))+n > maxFrame {
			return nil, errors.New("frame too large")
		}
		if !masked {
			return nil, errors.New("client frames must be masked")
		}
		var mask [4]byte
		if _, err := io.ReadFull(w.r, mask[:]); err != nil {
			return nil, err
		}
		data := make([]byte, n)
		if _, err := io.ReadFull(w.r, data); err != nil {
			return nil, err
		}
		for i := range data {
			data[i] ^= mask[i&3]
		}
		switch op {
		case 0x8:
			w.writeFrame(0x8, nil)
			return nil, io.EOF
		case 0x9:
			w.writeFrame(0xA, data)
		case 0xA:
		case 0x0, 0x1, 0x2:
			msg = append(msg, data...)
			if fin {
				return msg, nil
			}
		default:
			return nil, errors.New("bad opcode")
		}
	}
}
