---
name: release
description: Ship a new CraftCooldownAlert version - bump the TOC version, commit, tag, push, watch the GitHub Action, and verify the CurseForge upload. Use when asked to bump the version, cut/tag/publish a release, "push a release to CurseForge", or fix a failed release run.
---

# Release CraftCooldownAlert

Publishing is fully automated by `.github/workflows/release.yml`: pushing a `v*` tag packages the addon and uploads it to CurseForge project `1876267`. Do not upload by hand unless the workflow is broken.

## What the workflow does (and enforces)

1. Fails unless `## Version:` in `CraftCooldownAlert.toc` equals the tag minus the `v` (`v2.1.0` ↔ `2.1.0`).
2. Zips `CraftCooldownAlert.toc` + every root-level `*.lua` into `CraftCooldownAlert-<version>.zip`.
   ONLY those files ship: any new file must be a root-level `.lua` file or it will be missing from the release.
3. Uses `docs/changelogs/<version>.md` for both stores when present. Otherwise builds the changelog from `git log --no-merges --pretty='- %s'` for the range `<previous tag>..<tag>`, limited to `*.lua` and `CraftCooldownAlert.toc`,
   so CI/skill/README-only commits never reach players. Commit subjects on addon files become the public CurseForge changelog - write them for players.
   When commit subjects are not good enough prose, replace them afterwards with the `Update file metadata` workflow (`update-file.yml`) and a hand-written
   `docs/changelogs/<version>.md`.
4. Resolves the CurseForge game version: uses repo variable `CF_FOREVER_VERSION_ID` if set, otherwise requires exactly one version named `1.60.1`;
   fails with an ambiguous-match error otherwise.
5. `releaseType` is `beta` when the version contains a `-` (e.g. `2.2.0-beta1`), else `release`.
6. Uploads with `changelogType: markdown` and display name `CraftCooldownAlert <version>`, then exits non-zero on any non-200 response.
7. Publishes a GitHub Release for the tag (title `CraftCooldownAlert <version>`, notes from `docs/changelogs/<version>.md` if present, else the generated changelog) and attaches
   `CraftCooldownAlert-<version>.zip`. This needs `permissions: contents: write`; a pushed tag alone does NOT create a GitHub Release.

## Steps

### 1. Check the starting state

```bash
git status --short                     # must be clean; if not, show the user the diff and ask
git fetch origin --tags
git log --oneline "$(git describe --tags --abbrev=0)"..HEAD   # unreleased commits
git tag --list "v<next-version>*"      # must be empty; never re-use or move a published tag
```

Confirm `## Interface: 16001` (Forever 1.60.1) is still correct and that `## X-Curse-Project-ID: 1876267` is present. Confirm `gh auth status` works.

### 2. Derive the version (do not ask)

Only stop to ask if the change set mixes a breaking change *and* a new feature in a way that makes the bump genuinely ambiguous, or if
`git describe` finds no previous tag. Otherwise infer the bump from the commits and diff since the last tag, state the reasoning, and proceed:

| Bump | When | Evidence to look for |
|---|---|---|
| **major** | Breaking change for existing users | SavedVariables keys renamed/removed (`CraftCooldownAlertDB`, `CraftCooldownAlertShared`), a slash command or settings option removed, stored timestamps/schema reinterpreted, `## Interface` raised to an incompatible client |
| **minor** | Any new player-visible capability | New tab/panel, new command or argument, new tracked cooldown source, new option, new alert channel/behavior switch |
| **patch** | Fixes, wording, metadata only | Bug fixes, tooltips/copy, TOC notes, workflow/CI, README, refactors with no behavior change |

Rules:

- Pick the highest applicable level: one breaking change makes it major even if it also adds features; one feature makes it minor even if it also fixes bugs.
- This repo bumps on user-visible capability, not on commit count: `f1ee883` added cross-character tracking *and* combat suppression → `2.1.0`.
- Never infer a prerelease (`-beta1`) on your own: stay on a stable increment unless the user asked for a beta or the previous tag was itself a prerelease.
- If the working tree is still dirty with unfinished work, do not invent a version for it - that is a commit question, not a release question.

Then write the derived version into `## Version:` in `CraftCooldownAlert.toc`; the TOC remains the single source of truth and must match the tag.

Report the inference explicitly in the final summary, e.g. `2.1.2 (patch): commits since v2.1.1 are bugfixes in CraftCooldownAlert_UI.lua, no new options or SavedVariables changes`.

### Prepare player-facing changes before tagging

- Write `docs/changelogs/<version>.md` for visible changes. Explain new controls, required setup and any migration steps. Update the README and use the canonical project slug `craft-cooldown-alert`.
- Review the UI diff since the previous tag. For each changed view, use cua-driver to capture the running addon after reloading the candidate build in WoW Forever. Capture relevant tooltips and states without spending materials. Use native resolution, crop to the addon and inspect the result for legibility, chat, personal information and unrelated controls. Restore temporary filters and windows.
- Update the matching PNGs in `docs/screenshots/` and README links, keeping unchanged images. Commit the captures with the release. If WoW is unavailable, record what still needs capture and finish the other release steps.

### 3. Bump and commit

```bash
# edit `## Version: X.Y.Z` in CraftCooldownAlert.toc
git add -A
git commit -m "Release vX.Y.Z"        # or a descriptive subject for the feature commit, then this
```

Repo history style: sentence-case subjects, no `feat:`/`fix:` prefixes, version in parentheses when a release bundles features
(e.g. `Add cross-character tracking, hide alerts in combat (2.1.0)`).

### 4. Tag and push

```bash
git tag -a "vX.Y.Z" -m "CraftCooldownAlert X.Y.Z"
git push origin HEAD                  # push the branch first
git push origin "vX.Y.Z"              # then the tag, which triggers the release
```

### 5. Watch the run

```bash
gh run list --workflow=release.yml --limit 1
gh run watch "$(gh run list --workflow=release.yml --limit 1 --json databaseId -q '.[0].databaseId')" --exit-status
```

Report to the user: run URL, whether CurseForge accepted the file, the GitHub Release URL, and that new files sit in CurseForge moderation before appearing publicly.

### 6. Verify CurseForge

Check the [public files](https://www.curseforge.com/wow/addons/craft-cooldown-alert/files/all) and [author files](https://authors.curseforge.com/#/projects/1876267/files). Match the upload ID, version, game version 1.60.1, release type and changelog. Correct stale file notes with `update-file.yml` using that ID and the matching changelog. Never re-upload a working ZIP for metadata changes.

### 7. Refresh the CurseForge listing and gallery

As part of every release, review the listing against the shipped changes. Use the chrome-devtools skill with logged-in Chrome. Verify project 1876267 before saving.

1. For changed behavior, edit the [project description](https://authors.curseforge.com/#/projects/1876267/description) to explain current features, commands and limitations. Preserve unrelated details and links. Save and reopen to verify.
2. For changed UI, compare [Media](https://authors.curseforge.com/#/projects/1876267/media) with the fresh screenshots. Upload the new captures, set clear titles and captions, then verify the images loaded before replacing only the superseded entries. Preserve unrelated images.
3. Recheck the [public description](https://www.curseforge.com/wow/addons/craft-cooldown-alert), [gallery](https://www.curseforge.com/wow/addons/craft-cooldown-alert/gallery) and files. Report author-side acceptance, approval and public visibility separately. Note outstanding moderation, propagation or access issues and any remaining steps.

## Failure triage

| Symptom | Cause / fix |
|---|---|
| `TOC version (X) does not match tag (vY)` | Bump the TOC, amend/redo the commit, delete the local tag with `git tag -d`, retag, push again. Only safe while the tag was never published. |
| `Workflow does not have 'workflow_dispatch' trigger` / `not found on the default branch` | The workflow YAML is invalid or was just pushed: an unquoted `description:` containing `: ` breaks parsing, and dispatch needs seconds-to-minutes after a push. Fix the YAML, push, retry. |
| `CF_API_TOKEN is not set` | Repo secret `CF_API_TOKEN` is missing; run `gh secret set CF_API_TOKEN` (needs the publish token). |
| `Expected exactly one CurseForge game version named '1.60.1'` | Ambiguous duplicates; read the printed ids and `gh variable set CF_FOREVER_VERSION_ID`. |
| `CurseForge answered HTTP 4xx` | Read `curseforge-response.txt` in the run log: 401/403 token or project permission, 400 metadata/game version, 413 file too large. |
| Upload succeeded but nothing visible | Files stay pending CurseForge moderation; that is expected. |

## Housekeeping

- `dist/` and `.pi/tasks/` are ignored build/agent artifacts; never commit them.
- Replace the tag only before it is pushed. Once pushed, ship a new version instead.
