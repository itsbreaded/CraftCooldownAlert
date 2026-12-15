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
3. Builds the changelog from `git log --no-merges --pretty='- %s'` for the range `<previous tag>..<tag>`, limited to `*.lua` and `CraftCooldownAlert.toc`,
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

Check the files page, `https://www.curseforge.com/wow/addons/craft-cooldown-alert/files`, for the new `<version>` entry (it must list game version 1.60.1 and the correct release type). The description is NOT API-editable (no endpoint exists); if the release changes user-visible behavior, ask the user whether to update the project description in the authors console, which requires the logged-in Chrome session and a manual paste.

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
