# Craft Cooldown Alert

A World of Warcraft: Forever addon that flashes the screen red and posts a chat message whenever any profession cooldown you track becomes ready.

## Features

- Tracks known profession cooldowns (Tailoring, Alchemy, Leatherworking, item-based cooldowns such as the Salt Shaker, and the classic transmutes).
- Detects your known recipes and profession skill ranks, so only cooldowns you can actually use are alerted.
- Screen flash plus a chat announcement when one or more cooldowns finish. During combat the fullscreen flash and popup are skipped, so only the chat line is posted.
- `/cca` window listing every tracked cooldown with its remaining time; untick anything you do not want to see. Settings and window position are saved per character.
- Click **Craft** under a known recipe's timer to make one item. Hover for bag counts and missing quantities. When the profession is closed, click **Open** first, then **Craft** in the same row. Salt Shaker uses a **Use** button. Recipe checkboxes control alerts independently of crafting.
- The crafting window closes in combat. Use `/cca status` to check timers during combat.
- The Characters tab shows full Forever names, last-seen times, and each character's known, enabled cooldowns, including ready recipes. Unchecking a character mutes its alerts while you play another character and keeps its timers visible.
- Log in to each character once after updating to refresh older first-name-only records and confirm known recipes.
- Survives client restarts and 32-bit cooldown timer wraps.

## Screenshots

[Cooldowns and missing reagents](docs/screenshots/cooldowns.png) ? [Character cooldowns](docs/screenshots/characters.png)

## Installation

### CurseForge (recommended)

Install **Craft Cooldown Alert** from CurseForge — in the CurseForge app, in WowUp with the CurseForge provider, or from the project page:

https://www.curseforge.com/wow/addons/craft-cooldown-alert

CurseForge installs the latest release and keeps it updated automatically.

### Manual

Download the zip from the [CurseForge files page](https://www.curseforge.com/wow/addons/craft-cooldown-alert/files) and extract the `CraftCooldownAlert` folder into:

```
World of Warcraft/_forever_/Interface/AddOns/CraftCooldownAlert/
```

`CraftCooldownAlert.toc` must sit directly inside the `CraftCooldownAlert` folder.

## Optional Windows desktop alerts

[Download the Windows companion](https://github.com/itsbreaded/CraftCooldownAlert/releases/download/companion-v1.1.0/CraftCooldownAlert.exe) &middot; [Screenshots, setup and settings](companion/README.md)

Track cooldowns across characters, compare [estimated profits after auction fees](companion/README.md#compare-crafting-profits), and receive alerts after closing WoW. Log in to each character and use `/reload` or log out to save your timers. The companion reads those saves and updates itself separately from the addon.

## Commands

| Command | Action |
| --- | --- |
| `/cca` or `/craftcd` | Open or close the cooldown list window |
| `/cca test` | Trigger a test flash and chat alert |
| `/cca status` | Print remaining time for tracked cooldowns |
| `/cca status all` | Print remaining time for every cooldown |

## Compatibility

- Targets **WoW Forever** (`Interface: 16001`).
- No external libraries.

## Releasing

Use the [release skill](.agents/skills/release/SKILL.md) with the target and optional version.

- `$release companion` follows the [Windows release guide](.agents/skills/release/companion.md). A `companion-vX.Y.Z` tag publishes the signed desktop update on GitHub. Review the companion README and refresh screenshots of changed features before publishing.
- `$release addon` follows the [addon release guide](.agents/skills/release/addon.md) for CurseForge and GitHub.

### Addon publishing

Bump `## Version:` in `CraftCooldownAlert.toc`, commit, then tag the commit `v<MAJOR.MINOR.PATCH>` matching that version and push the tag. The GitHub Actions workflow validates the version, zips the addon folder, and uploads the zip to the CurseForge project (ID `1876267`) using `docs/changelogs/<version>.md` when present or the addon commit subjects otherwise. Tags containing a hyphen (for example `v2.1.0-beta.1`) are uploaded as Beta files; all others as Release files. To replace an uploaded file's changelog with hand-written notes, run the `Update file metadata` workflow with the file ID and a markdown file such as `docs/changelogs/2.1.0.md`.

For each addon release, verify the file metadata, refresh the CurseForge description for changed behavior and replace outdated gallery images with fresh in-game captures of changed views. See the [release checklist](.agents/skills/release/SKILL.md) for the steps.

Required repository secret: `CF_API_TOKEN` (CurseForge author API token). Optional repository variables: `CF_PROJECT_ID` (defaults to `1876267`), `FOREVER_GAME_VERSION` (defaults to `1.60.1`), and `CF_FOREVER_VERSION_ID` to pin a specific CurseForge game-version ID if `1.60.1` is not unique in their API.

## License

[MIT](LICENSE)
