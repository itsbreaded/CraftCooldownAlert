package main

import (
	"crypto/sha256"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestReleaseSelection(t *testing.T) {
	feed := `[{"tag_name":"v99.0.0"},{"tag_name":"companion-v2.0.0","draft":true},
 {"tag_name":"companion-v1.11.0","prerelease":true},{"tag_name":"companion-v2.0.0-beta"},
 {"tag_name":"companion-v1.10.0","assets":[{"name":"CraftCooldownAlert.exe","digest":"example"}]},
 {"tag_name":"companion-v1.9.1"}]`
	get := func(string, int64) ([]byte, error) { return []byte(feed), nil }
	c, err := check("1.9.0", get)
	if err != nil || c.version != "1.10.0" || c.digest != "example" {
		t.Fatal(c, err)
	}
	for _, current := range []string{"1.10.0", "2.0.0"} {
		c, err = check(current, get)
		if err != nil || c.version != "" {
			t.Fatal("same version or downgrade", c, err)
		}
	}
}

func TestBadSignature(t *testing.T) {
	data := []byte("modified")
	c := candidate{"1.1.0", fmt.Sprintf("sha256:%x", sha256.Sum256(data))}
	_, err := c.download(func(url string, _ int64) ([]byte, error) {
		if strings.HasSuffix(url, ".sig") {
			return make([]byte, 64), nil
		}
		return data, nil
	})
	if err == nil {
		t.Fatal("accepted an unsigned replacement")
	}
}

func TestInstall(t *testing.T) {
	for _, fail := range []bool{true, false} {
		exe := filepath.Join(t.TempDir(), "running app.exe")
		backup := exe + ".bak"
		if err := os.WriteFile(exe, []byte("old"), 0700); err != nil {
			t.Fatal(err)
		}
		err := install(exe, backup, []byte("new"), func() error {
			if fail {
				return errors.New("failed restart")
			}
			return nil
		})
		if (err != nil) != fail {
			t.Fatal(err)
		}
		data, err := os.ReadFile(exe)
		if err != nil || fail && string(data) != "old" || !fail && string(data) != "new" {
			t.Fatal(string(data), err)
		}
		if !fail {
			old, err := os.ReadFile(backup)
			if err != nil || string(old) != "old" {
				t.Fatal(err)
			}
		}
	}
}
