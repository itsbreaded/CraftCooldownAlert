# Craft Cooldown Alert

Track profession cooldowns across your World of Warcraft: Forever characters. The addon alerts you in game. The optional **[Windows companion app](companion/README.md)** keeps you updated after you log out.

**[Get the WoW addon on CurseForge](https://www.curseforge.com/wow/addons/craft-cooldown-alert)** · **[Download the Windows app (x64)](https://github.com/itsbreaded/CraftCooldownAlert/releases/download/companion-v2.0.0/CraftCooldownAlert.exe)** · [Addon setup](#installation)

## Windows companion app

See which characters can craft now, when each cooldown ends, and what you could earn after buying reagents and paying auction fees. Choose your auction house and hover over a profit estimate for the full breakdown.

**[Open the companion guide](companion/README.md)** · [Auction prices and profit calculations](companion/README.md#compare-crafting-profits) · [Desktop alerts and settings](companion/README.md#get-desktop-alerts)

![Windows companion dashboard showing cooldowns across characters, ready recipes and estimated profits](docs/screenshots/companion/dashboard.png)

**Get alerts while WoW is closed.** Log in to each character with the addon installed. After crafting, use `/reload` or log out so WoW saves the new timers. Leave the companion running in the system tray to get a desktop notification when a craft is ready.

![Desktop notification showing that Rowan can transmute Arcanite, with View cooldowns and Dismiss buttons](docs/screenshots/companion/alert.png)

## WoW addon features

- Tracks known profession cooldowns (Tailoring, Alchemy, Leatherworking, item-based cooldowns such as the Salt Shaker, and the classic transmutes).
- Detects your known recipes and profession skill ranks, so only cooldowns you can actually use are alerted.
- Screen flash plus a chat announcement when one or more cooldowns finish. During combat the fullscreen flash and popup are skipped, so only the chat line is posted.
- Click **Suppress** to dismiss the current alerts, even for another character. Switching characters keeps those alerts dismissed until the next cooldown cycle.
- `/cca` window listing every tracked cooldown with its remaining time; untick anything you do not want to see. Settings and window position are saved per character.
- Click **Craft** under a known recipe's timer to make one item. Hover for bag counts and missing quantities. When the profession is closed, click **Open** first, then **Craft** in the same row. Salt Shaker uses a **Use** button. Recipe checkboxes control alerts independently of crafting.
- The crafting window closes in combat. Use `/cca status` to check timers during combat.
- The Characters tab shows full Forever names, last-seen times, and each character's known, enabled cooldowns, including ready recipes. Unchecking a character mutes its alerts while you play another character and keeps its timers visible.
- Log in to each character once after updating to refresh older first-name-only records and confirm known recipes.
- Survives client restarts and 32-bit cooldown timer wraps.

## WoW addon screenshots

[Cooldowns and missing reagents](docs/screenshots/cooldowns.png) · [Character cooldowns](docs/screenshots/characters.png)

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
