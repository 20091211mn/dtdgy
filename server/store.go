package main

import (
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"os"
	"path/filepath"
	"sort"
	"sync"
	"time"
)

type GameRec struct {
	ID     string   `json:"id"`
	White  string   `json:"white"`
	Black  string   `json:"black"`
	Result string   `json:"result"`
	Reason string   `json:"reason"`
	Cat    string   `json:"cat"`
	Moves  []string `json:"moves"`
	Base   int      `json:"base"`
	Inc    int      `json:"inc"`
	At     int64    `json:"at"`
}

type Account struct {
	Token   string             `json:"token"`
	Name    string             `json:"name"`
	Avatar  int                `json:"avatar,omitempty"`
	Country string             `json:"country,omitempty"`
	Photo   string             `json:"photo,omitempty"`
	Created int64              `json:"created"`
	Ratings map[string]*Rating `json:"ratings"`
	Recent  []GameRec          `json:"recent"`
}

func (a *Account) rating(cat string) *Rating {
	r := a.Ratings[cat]
	if r == nil {
		r = NewRating()
		a.Ratings[cat] = r
	}
	return r
}

type Store struct {
	mu     sync.Mutex
	path   string
	byTok  map[string]*Account
	byName map[string]*Account
	dirty  bool
}

func newToken() string {
	b := make([]byte, 16)
	rand.Read(b)
	return hex.EncodeToString(b)
}

func OpenStore(path string) *Store {
	s := &Store{path: path, byTok: map[string]*Account{}, byName: map[string]*Account{}}
	if data, err := os.ReadFile(path); err == nil {
		var list []*Account
		if json.Unmarshal(data, &list) == nil {
			for _, a := range list {
				if a.Ratings == nil {
					a.Ratings = map[string]*Rating{}
				}
				s.byTok[a.Token] = a
				s.byName[lower(a.Name)] = a
			}
		}
	}
	go func() {
		for range time.Tick(5 * time.Second) {
			s.Flush()
		}
	}()
	return s
}

func lower(x string) string {
	b := []byte(x)
	for i, c := range b {
		if c >= 'A' && c <= 'Z' {
			b[i] = c + 32
		}
	}
	return string(b)
}

func validName(n string) bool {
	if len(n) < 3 || len(n) > 16 {
		return false
	}
	for _, c := range n {
		ok := (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_'
		if !ok {
			return false
		}
	}
	return true
}

// Login finds the account by token or creates a new one. Callers hold no lock.
func (s *Store) Login(token, wanted string) *Account {
	s.mu.Lock()
	defer s.mu.Unlock()
	if a, ok := s.byTok[token]; ok && token != "" {
		return a
	}
	name := wanted
	if !validName(name) || s.byName[lower(name)] != nil {
		for {
			b := make([]byte, 2)
			rand.Read(b)
			name = "Player" + hex.EncodeToString(b)
			if s.byName[lower(name)] == nil {
				break
			}
		}
	}
	a := &Account{Token: newToken(), Name: name, Created: time.Now().Unix(), Ratings: map[string]*Rating{}}
	s.byTok[a.Token] = a
	s.byName[lower(name)] = a
	s.dirty = true
	return a
}

func (s *Store) Rename(a *Account, name string) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	if !validName(name) {
		return false
	}
	if o := s.byName[lower(name)]; o != nil && o != a {
		return false
	}
	delete(s.byName, lower(a.Name))
	a.Name = name
	s.byName[lower(name)] = a
	s.dirty = true
	return true
}

func (s *Store) Touch() {
	s.mu.Lock()
	s.dirty = true
	s.mu.Unlock()
}

type LBRow struct {
	Name  string `json:"name"`
	R     int    `json:"r"`
	Games int    `json:"games"`
}

func (s *Store) Leaderboard(cat string, n int) []LBRow {
	s.mu.Lock()
	defer s.mu.Unlock()
	rows := []LBRow{}
	for _, a := range s.byTok {
		if r := a.Ratings[cat]; r != nil && r.Games >= 5 && !r.Provisional() {
			rows = append(rows, LBRow{a.Name, int(r.R + 0.5), r.Games})
		}
	}
	sort.Slice(rows, func(i, j int) bool { return rows[i].R > rows[j].R })
	if len(rows) > n {
		rows = rows[:n]
	}
	return rows
}

func (s *Store) Flush() {
	s.mu.Lock()
	if !s.dirty {
		s.mu.Unlock()
		return
	}
	list := make([]*Account, 0, len(s.byTok))
	for _, a := range s.byTok {
		list = append(list, a)
	}
	data, err := json.Marshal(list)
	s.dirty = false
	s.mu.Unlock()
	if err != nil {
		return
	}
	os.MkdirAll(filepath.Dir(s.path), 0o755)
	tmp := s.path + ".tmp"
	if os.WriteFile(tmp, data, 0o600) == nil {
		os.Rename(tmp, s.path)
	}
}
