# Releasing the Windows companion

Update the version in `companion/update.go`, the README download link and `docs/companion/<version>.md`. From the companion directory, run `./build.ps1 -Test` and `go vet ./...`. Commit and push the source first, then push an annotated `companion-vX.Y.Z` tag at that commit. Use a fresh stable tag for each release.

The companion workflow tests, builds, and signs the Windows x64 EXE. It publishes the EXE and detached signature to GitHub and leaves the latest addon release and CurseForge alone. Verify both assets, a manual update check, and an upgrade from an older build. Do not replace assets after publication.

The signing seed lives in the GitHub Actions secret `COMPANION_SIGNING_SEED`. The matching public key is in `internal/release`. Keep the secret available. Changing or losing it without first shipping a transition signed by the old key requires users to install a new trusted EXE manually.
