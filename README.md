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

[Download CraftCooldownAlert.exe for Windows x64](https://github.com/itsbreaded/CraftCooldownAlert/releases/download/companion-v1.0.0/CraftCooldownAlert.exe) and save it to a writable folder. Run it to see local ready times, live countdowns, and the latest WoW save time. **Test notification** shows a 20-second popup and plays the Windows exclamation sound. Click the blue clock in the system tray or run the EXE again to reopen the window. Right-click the clock to exit.

- **Start with Windows** launches the app in the tray when you sign in. It defaults to off. If you move the EXE, switch this off and back on from its new location.
- **Close to tray** keeps alerts running when you click X or press Alt+F4. It defaults to on. Turn it off to exit the app when you close the dashboard.

Log in to each character once. The addon updates timers in memory when you craft. WoW writes them to disk on logout, clean exit, or `/reload`. Use `/reload` to sync while staying logged in. A crash can leave the previous save in place.

The companion checks GitHub on launch and every six hours. **Check for updates** runs a manual check. A newer stable companion release installs automatically after verification against the GitHub SHA-256 digest and the embedded Ed25519 public key. The app restarts in place, preserving tray mode and settings. These updates never change the WoW addon. The signature is for the companion updater, not a Windows Authenticode certificate.

The app checks all accounts every 10 seconds. It follows character and recipe alert settings from the last save. Suppressed or previously announced recipes stay visible as **Ready (silent)** until you start a new cooldown. It can also notify while WoW is running, so you may hear both alerts. On launch or wake it catches up on overdue deadlines once. The app displays its own popup, so Windows notification banners are optional. Desktop alert history stays in `%LOCALAPPDATA%\CraftCooldownAlert\notifications.txt` and never changes the game files.

The EXE finds the game when placed anywhere under `_forever_` or when WoW is in the default Program Files (x86) location. Otherwise pass the full path to the `_forever_` folder as its first argument.

To build from source on Windows with Go 1.25 or later, run `./companion/build.ps1 -Test` in PowerShell. Copy `dist/CraftCooldownAlert.exe` wherever you want to keep it. The companion is separate from the addon ZIP.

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

Bump `## Version:` in `CraftCooldownAlert.toc`, commit, then tag the commit `v<MAJOR.MINOR.PATCH>` matching that version and push the tag. The GitHub Actions workflow validates the version, zips the addon folder, and uploads the zip to the CurseForge project (ID `1876267`) using `docs/changelogs/<version>.md` when present or the addon commit subjects otherwise. Tags containing a hyphen (for example `v2.1.0-beta.1`) are uploaded as Beta files; all others as Release files. To replace an uploaded file's changelog with hand-written notes, run the `Update file metadata` workflow with the file ID and a markdown file such as `docs/changelogs/2.1.0.md`.

For each release, verify the file metadata, refresh the CurseForge description for changed behavior and replace outdated gallery images with fresh in-game captures of changed views. See the [release checklist](.agents/skills/release/SKILL.md) for the steps.

Required repository secret: `CF_API_TOKEN` (CurseForge author API token). Optional repository variables: `CF_PROJECT_ID` (defaults to `1876267`), `FOREVER_GAME_VERSION` (defaults to `1.60.1`), and `CF_FOREVER_VERSION_ID` to pin a specific CurseForge game-version ID if `1.60.1` is not unique in their API.

## License

[MIT](LICENSE)
