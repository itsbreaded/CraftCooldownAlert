# Windows companion release

Use this guide for the native C++ app. The companion publishes only to GitHub. Leave the addon TOC, addon ZIP, CurseForge listing and addon screenshots unchanged.

## Prepare

1. Check `git status --short`, `git fetch origin --tags` and `gh auth status`. Find the baseline with `git describe --tags --match 'companion-v[0-9]*' --abbrev=0`. Review the diff since that tag, including new files. Check `git tag --list companion-vX.Y.Z` and `git ls-remote origin refs/tags/companion-vX.Y.Z` before tagging.
2. Use the requested stable X.Y.Z. If omitted, increment the patch for fixes and refinements, minor for new capabilities or major for incompatible changes. Confirm it is newer than the last stable companion. The workflow and updater accept stable numeric versions only.
3. Set `#define APP_VERSION "X.Y.Z"` in `companion/version.h`. Write user-facing notes in `docs/companion/X.Y.Z.md`. Include any required manual steps. Update the download URLs in both READMEs and the companion release notes link. Avoid GitHub's generic latest-release URL because it points to the addon.
4. On Windows x64, from `companion/`, use MSVC with the Windows SDK and run `./build.ps1 -Test`. Check changed features in the candidate EXE. Keep generated binaries out of commits.

## Review the GitHub app page on every release

- Compare the release diff with `companion/README.md` and the companion section of the root README. Update the page whenever features, controls, defaults, setup, limits or update behavior change. Keep installation and download instructions consistent. Link the root README to the app page.
- For changed views, use the cua-driver skill to capture fresh window-only screenshots from the candidate EXE at native resolution. Include relevant states such as a long list, a muted recipe or an alert. Reuse unchanged screenshots. Inspect each PNG for readable controls, complete rendering and privacy before staging it.
- Use fictional characters in a temporary game folder with `WTF/Account/Example/SavedVariables/CraftCooldownAlert.lua`. Pass the game folder to the EXE and isolate notification history by setting LOCALAPPDATA only for the test process. For a ready popup, include a known, unsuppressed, unannounced recipe with a positive deadline just in the past. Do not modify real saves or startup settings. The app is single-instance, so close the running copy before testing and restore its original location and state afterwards.
- Store PNGs in `docs/screenshots/companion/`. Reference them with relative paths and descriptive alt text. Verify the links, including filename case, and stage the updated page and screenshots with the release. If a view cannot be captured, identify the outstanding capture explicitly.

## Publish

Follow the shared commit and tag safeguards in [the release skill](SKILL.md). Run commands from the repository root. Substitute the selected version and the matching run ID.

```powershell
git diff --cached --check
git diff --cached --stat
git commit -m "Describe the companion changes (X.Y.Z)"
git push origin HEAD
git tag -a companion-vX.Y.Z -m "Craft Cooldown Alert Companion X.Y.Z"
git push origin companion-vX.Y.Z
gh run list --workflow companion.yml --branch companion-vX.Y.Z --commit (git rev-parse HEAD)
gh run watch RUN_ID --exit-status
gh release view companion-vX.Y.Z --json url,assets,isDraft,isPrerelease
```

The workflow in `.github/workflows/companion.yml` builds and signs the Windows x64 EXE. The GitHub Actions secret `COMPANION_SIGNING_SEED` matches the public key in `companion/update.cpp`. The CI-only Node script signs the same version and SHA-256 message as 1.x. The workflow runs the signed EXE with `--verify` and the signature path before publishing. Keep the seed out of source, logs and local builds. If signing fails, diagnose the secret and public key mismatch. Rotating the key without a transition signed by the old key breaks existing installations.

## Verify

- Check the stable GitHub release for `CraftCooldownAlert.exe` and its 64-byte `.sig`. Verify the addon still has GitHub's Latest designation. Open the companion GitHub page and verify the download, notes and rendered screenshots.
- Use **Check for updates** on a previous version in a writable folder. Confirm it installs the signed release, restarts in place, preserves settings and tray state, and removes the temporary backup. Compare `Get-FileHash` for the installed EXE with the GitHub asset digest. Check again for **Up to date**.
- If the public feed lags, verify the release through GitHub and retry the check. For a failed update, inspect version ordering, asset names, SHA-256 digest, signature, write permissions and restart behavior. Keep verification enabled. Report any failed or unverified steps.
