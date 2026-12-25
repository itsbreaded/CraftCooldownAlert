package main

import (
	"bytes"
	"errors"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"text/scanner"
	"time"
)

type cooldown struct {
	id, character, recipe, key string
	ready                      int64
	muted                      bool
}

// Read only the string-keyed subset of SavedVariables used by the addon.
type table map[string]any
type parser struct {
	scanner.Scanner
	token   rune
	invalid bool
}

func (p *parser) advance() {
	p.token = p.Scan()
	for p.token == '-' && p.Peek() == '-' {
		for c := p.Next(); c != '\n' && c != scanner.EOF; c = p.Next() {
		}
		p.token = p.Scan()
	}
}
func (p *parser) take(token rune) string {
	if p.token != token {
		p.invalid = true
		return ""
	}
	s := p.TokenText()
	p.advance()
	if token == scanner.String {
		value, err := strconv.Unquote(s)
		if err != nil {
			p.invalid = true
		}
		return value
	}
	return s
}
func (p *parser) read(depth int) table {
	if depth > 12 {
		p.invalid = true
		return nil
	}
	result := table{}
	p.take('{')
	for !p.invalid && p.token != '}' {
		p.take('[')
		key := p.take(scanner.String)
		p.take(']')
		p.take('=')
		switch p.token {
		case '{':
			result[key] = p.read(depth + 1)
		case scanner.Int, scanner.Float, scanner.String, scanner.Ident:
			result[key] = p.take(p.token)
		default:
			p.invalid = true
		}
		if p.token != '}' {
			p.take(',')
		}
	}
	p.take('}')
	return result
}

func parse(data []byte) (table, error) {
	var p parser
	p.Init(bytes.NewReader(data))
	p.Error = func(*scanner.Scanner, string) { p.invalid = true }
	p.advance()
	if p.take(scanner.Ident) != "CraftCooldownAlertShared" {
		return nil, errors.New("missing addon data")
	}
	p.take('=')
	chars, ok := p.read(0)["chars"].(table)
	if !ok || p.invalid || p.token != scanner.EOF {
		return nil, errors.New("incomplete addon data")
	}
	return chars, nil
}

func recipe(key string) string {
	switch key {
	case "saltshaker":
		return "Salt Shaker"
	case "mooncloth":
		return "Mooncloth"
	}
	parts := strings.Split(key, "_")
	for i, s := range parts {
		if s != "to" && len(s) > 0 {
			parts[i] = strings.ToUpper(s[:1]) + s[1:]
		}
	}
	return "Transmute: " + strings.Join(parts, " ")
}

func load(root string) ([]cooldown, time.Time, error) {
	var list []cooldown
	var latest time.Time
	dirs, err := os.ReadDir(root)
	if err != nil {
		return nil, latest, err
	}
	for _, dir := range dirs {
		if !dir.IsDir() {
			continue
		}
		account := filepath.Join(root, dir.Name())
		path := filepath.Join(account, "SavedVariables", "CraftCooldownAlert.lua")
		info, err := os.Stat(path)
		if os.IsNotExist(err) {
			continue
		}
		if err != nil {
			return nil, latest, err
		}
		if info.ModTime().After(latest) {
			latest = info.ModTime()
		}
		data, err := os.ReadFile(path)
		if err != nil {
			return nil, latest, err
		}
		chars, err := parse(data)
		if err != nil {
			return nil, latest, err
		}
		for guid, v := range chars {
			char, _ := v.(table)
			if char["tracking"] == "false" {
				continue
			}
			name, _ := char["name"].(string)
			if name == "" {
				name = guid
			}
			cds, _ := char["cooldowns"].(table)
			for key, v := range cds {
				state, _ := v.(table)
				if state["known"] != "true" {
					continue
				}
				raw, _ := state["readyAt"].(string)
				ready, err := strconv.ParseFloat(raw, 64)
				// Zero explicitly means ready. A missing deadline is unknown.
				if err == nil && ready >= 0 && ready < 253402300799 {
					list = append(list, cooldown{
						id:        account + "|" + guid + "|" + key,
						character: name, recipe: recipe(key), key: key, ready: int64(math.Ceil(ready)),
						muted: state["alerted"] == "true" || state["suppressed"] == "true",
					})
				}
			}
		}
	}
	if latest.IsZero() {
		return nil, latest, os.ErrNotExist
	}
	slices.SortFunc(list, func(a, b cooldown) int {
		if a.ready == b.ready {
			return strings.Compare(a.id, b.id)
		}
		if a.ready < b.ready {
			return -1
		}
		return 1
	})
	return list, latest, nil
}

type history map[string]int64

func readHistory(path string) (history, error) {
	sent := history{}
	data, err := os.ReadFile(path)
	if os.IsNotExist(err) {
		return sent, nil
	}
	if err != nil {
		return nil, err
	}
	for _, line := range strings.Split(string(data), "\n") {
		raw, key, ok := strings.Cut(strings.TrimSuffix(line, "\r"), "\t")
		if n, err := strconv.ParseInt(raw, 10, 64); ok && err == nil {
			sent[key] = n
		}
	}
	return sent, nil
}
func (sent history) save(path string) error {
	if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
		return err
	}
	var buf bytes.Buffer
	for key, n := range sent {
		fmt.Fprintf(&buf, "%d\t%s\n", n, key)
	}
	if err := os.WriteFile(path+".tmp", buf.Bytes(), 0600); err != nil {
		return err
	}
	return os.Rename(path+".tmp", path)
}
func (sent history) due(list []cooldown, now int64) []cooldown {
	var due []cooldown
	for _, t := range list {
		// WoW can round repeated saves of the same deadline a second apart.
		if !t.muted && t.ready > 0 && t.ready <= now && t.ready > sent[t.id]+2 {
			due = append(due, t)
		}
	}
	return due
}
