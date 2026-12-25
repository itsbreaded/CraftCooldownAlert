package main

import (
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"craftcooldownalert/internal/release"
)

var version = "1.0.0"

const (
	repo        = "itsbreaded/CraftCooldownAlert"
	releasesAPI = "https://api.github.com/repos/" + repo + "/releases"
	downloads   = "https://github.com/" + repo + "/releases/download/"
	maxBinary   = 32 << 20
)

type published struct {
	Tag        string `json:"tag_name"`
	Draft      bool
	Prerelease bool
	Assets     []struct{ Name, Digest string }
}

func number(s string) (uint64, bool) {
	parts := strings.Split(s, ".")
	if len(parts) != 3 {
		return 0, false
	}
	var n uint64
	for _, p := range parts {
		v, err := strconv.ParseUint(p, 10, 21)
		if err != nil || strconv.FormatUint(v, 10) != p {
			return 0, false
		}
		n = n<<21 | v
	}
	return n, true
}

type candidate struct{ version, digest string }

func newest(list []published, current string) (candidate, error) {
	best, ok := number(current)
	if !ok {
		return candidate{}, errors.New("invalid installed version")
	}
	var result candidate
	for _, r := range list {
		v, match := strings.CutPrefix(r.Tag, release.Prefix)
		n, ok := number(v)
		if !match || !ok || r.Draft || r.Prerelease || n <= best {
			continue
		}
		result = candidate{version: v}
		for _, a := range r.Assets {
			if a.Name == release.Asset {
				result.digest = a.Digest
			}
		}
		best = n
	}
	return result, nil
}

func fetch(url string, limit int64) ([]byte, error) {
	client := http.Client{Timeout: 60 * time.Second, CheckRedirect: func(req *http.Request, via []*http.Request) error {
		host := req.URL.Hostname()
		if len(via) > 5 || req.URL.Scheme != "https" || (host != "github.com" && !strings.HasSuffix(host, ".githubusercontent.com")) {
			return errors.New("unexpected update redirect")
		}
		return nil
	}}
	resp, err := client.Get(url)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("GitHub returned %s", resp.Status)
	}
	data, err := io.ReadAll(io.LimitReader(resp.Body, limit+1))
	if int64(len(data)) > limit {
		return nil, errors.New("file too large")
	}
	return data, err
}

type getter func(string, int64) ([]byte, error)

func check(current string, get getter) (candidate, error) {
	for page := 1; page <= 10; page++ {
		data, err := get(fmt.Sprintf("%s?per_page=100&page=%d", releasesAPI, page), 8<<20)
		if err != nil {
			return candidate{}, err
		}
		var list []published
		if err = json.Unmarshal(data, &list); err != nil {
			return candidate{}, err
		}
		c, err := newest(list, current)
		if err != nil || c.version != "" || len(list) < 100 {
			return c, err
		}
		for _, r := range list {
			if r.Tag == release.Prefix+current {
				return candidate{}, nil
			}
		}
	}
	return candidate{}, errors.New("no recent companion release")
}

func (c candidate) download(get getter) ([]byte, error) {
	url := downloads + release.Prefix + c.version + "/" + release.Asset
	sig, err := get(url+".sig", ed25519.SignatureSize)
	if err != nil {
		return nil, err
	}
	data, err := get(url, maxBinary)
	if err != nil {
		return nil, err
	}
	if fmt.Sprintf("sha256:%x", sha256.Sum256(data)) != c.digest || !release.Verify(c.version, data, sig) {
		return nil, errors.New("release verification failed")
	}
	return data, nil
}

// Keep the old file until the replacement has initialized its window and tray.
func install(exe, backup string, data []byte, start func() error) error {
	f, err := os.CreateTemp(filepath.Dir(exe), ".cca-*.tmp")
	if err != nil {
		return err
	}
	stage := f.Name()
	defer os.Remove(stage)
	_, err = f.Write(data)
	if err == nil {
		err = f.Sync()
	}
	if closeErr := f.Close(); err == nil {
		err = closeErr
	}
	if err != nil {
		return err
	}
	if _, err = os.Lstat(backup); !os.IsNotExist(err) {
		return errors.New("backup path unavailable")
	}
	if err = os.Rename(exe, backup); err != nil {
		return err
	}
	if err = os.Rename(stage, exe); err == nil {
		err = start()
		if err == nil {
			return nil
		}
		if moveErr := os.Rename(exe, stage); moveErr != nil {
			return fmt.Errorf("previous app saved at %s: %w", backup, moveErr)
		}
	}
	if rollback := os.Rename(backup, exe); rollback != nil {
		return fmt.Errorf("previous app saved at %s: %w", backup, rollback)
	}
	return err
}
