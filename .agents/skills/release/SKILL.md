---
name: release
description: Prepare, publish and verify CraftCooldownAlert releases for the WoW addon on CurseForge and GitHub or the Windows companion with signed GitHub updates. Use for version bumps, release tags, publishing and failed release runs.
---

# Release CraftCooldownAlert

## Select the target

Accept `$release addon [version]` and `$release companion [version]`, or the equivalent in plain language. Treat a supplied version as authoritative within the selected workflow's supported format. A request to prepare or bump alone does not authorize publication.

| Target | Signals | Source of version | Tag | Instructions |
| --- | --- | --- | --- | --- |
| `addon` | WoW, Lua, TOC, CurseForge, addon ZIP | `CraftCooldownAlert.toc` | `vX.Y.Z` | [Addon release](addon.md) |
| `companion` | Windows, desktop app, C++, EXE, tray, updater | `companion/version.h` | `companion-vX.Y.Z` | [Companion release](companion.md) |

Read the linked instructions for the selected target. If the request and context leave the target unclear, ask the user to choose **WoW addon** or **Windows companion** before editing or publishing. GitHub alone is ambiguous. If explicitly asked to ship both, follow each guide with independent versions, notes, tags and verification.

For every companion release, review the GitHub app page in `companion/README.md`. Update it for feature changes and refresh screenshots of changed views before tagging, following the companion guide.

## Scope and safeguards

- Fetch tags, confirm the remote and GitHub identity, and review the working tree including untracked files. Include changes the user requested. Keep unrelated work out of the commit. If scope is unclear, summarize the diff and ask before including it.
- Find the previous release using the selected tag family. An unfiltered latest tag can belong to the other product.
- Check both local and remote tags for collisions. Never move a pushed tag or overwrite published assets. For a failed run inspect the logs and any existing release before retrying. Reuse the run for transient failures only when safe. Ship code fixes under a new version.
- Stage explicit source, tests, documentation and workflow paths. Keep build outputs, signing material, local saves and test fixtures with real account data out of Git. Preserve existing user files and clean up generated build outputs after verification.
- Push the branch before the annotated tag. Find the run by workflow, tag and commit. If it is not listed yet, wait for it. Report the target, version, run URL, release URL, verification results and any outstanding issues.
