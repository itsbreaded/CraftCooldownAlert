// Command sign is only used by the companion release workflow.
package main

import (
	"craftcooldownalert/internal/release"
	"crypto/ed25519"
	"encoding/base64"
	"log"
	"os"
)

func main() {
	if len(os.Args) != 3 {
		log.Fatal("usage: sign VERSION EXE")
	}
	version, path := os.Args[1], os.Args[2]
	data, err := os.ReadFile(path)
	if err != nil {
		log.Fatal(err)
	}
	seed, err := base64.StdEncoding.DecodeString(os.Getenv("COMPANION_SIGNING_SEED"))
	if err != nil || len(seed) != ed25519.SeedSize {
		log.Fatal("Missing or invalid release key")
	}
	sig := ed25519.Sign(ed25519.NewKeyFromSeed(seed), release.Message(version, data))
	if !release.Verify(version, data, sig) {
		log.Fatal("Signing key does not match the app")
	}
	if err := os.WriteFile(path+".sig", sig, 0644); err != nil {
		log.Fatal(err)
	}
}
