package release

import (
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/base64"
	"fmt"
)

const (
	PublicKey = "9dBzuRLUxgG8XmEnZ9QI923+ieTv0DrUZoMKoaWr+CA="
	Asset     = "CraftCooldownAlert.exe"
	Prefix    = "companion-v"
)

func Message(version string, data []byte) []byte {
	return []byte(fmt.Sprintf("CraftCooldownAlert windows-amd64 %s\n%x", version, sha256.Sum256(data)))
}

func Verify(version string, data, signature []byte) bool {
	pub, err := base64.StdEncoding.DecodeString(PublicKey)
	return err == nil && len(pub) == ed25519.PublicKeySize && ed25519.Verify(pub, Message(version, data), signature)
}
