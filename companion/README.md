# Craft Cooldown Alert for Windows

See which character can craft next, even with World of Warcraft closed. This optional desktop app reads the timers saved by the [Craft Cooldown Alert addon](../README.md) for WoW Forever.

**[Download for Windows x64](https://github.com/itsbreaded/CraftCooldownAlert/releases/download/companion-v1.0.1/CraftCooldownAlert.exe)** · [What's new in 1.0.1](https://github.com/itsbreaded/CraftCooldownAlert/releases/tag/companion-v1.0.1) · [Get the addon](https://www.curseforge.com/wow/addons/craft-cooldown-alert)

![Dashboard showing three ready crafts and eight upcoming cooldowns across sample characters, with a scrollbar beside the list](../docs/screenshots/companion/dashboard.png)

## Get started

1. Install the addon and log in to each character you want to track. Open `/cca` and check the characters and recipes you want.
2. Use `/reload` or log out to save the timers. WoW keeps new crafts in memory until you reload the UI, log out or exit normally.
3. Save **CraftCooldownAlert.exe** in a writable folder such as your desktop and run it. No installer is required. Choose **Test notification** to check the popup and sound.

The companion looks for the default WoW Forever installation. For another location, place the EXE under `_forever_` or pass that folder as the first argument. For example, in PowerShell run

```powershell
.\CraftCooldownAlert.exe "D:\Games\World of Warcraft\_forever_"
```

## Read the cooldown list

Ready recipes appear first, followed by upcoming crafts in deadline order. Each countdown includes the local time the recipe becomes available. **Silent** means the addon already announced the recipe or you suppressed it. It stays visible until you craft again.

The window grows to seven rows. With eight or more cooldowns, use the mouse wheel, drag the scrollbar, or press the arrow keys, Page Up, Page Down, Home or End. The column headings and settings stay in place.

**Last WoW save** shows when WoW last wrote the data. The app checks all accounts every 10 seconds. **Refresh** reads the file immediately. If a new craft is missing, use `/reload` in WoW first.

## Get desktop alerts

![Crafting ready alert for Rowan's Arcanite transmute with View cooldowns and Dismiss buttons](../docs/screenshots/companion/alert.png)

When a cooldown finishes, the app plays the Windows exclamation sound and displays a popup for 20 seconds. Click **View cooldowns** to open the dashboard. The app catches up on overdue timers after sleep or restart. If you leave it open while playing, you may also see the in-game alert.

| Setting | Default | What it does |
| --- | --- | --- |
| Start with Windows | Off | Starts quietly in the tray when you sign in. If you move the EXE, switch this off and back on from the new location. |
| Close to tray | On | Keeps alerts running when you close the window. Turn it off to quit when you close the window. |

Click the clock in the system tray or run the EXE again to reopen the dashboard. Right-click the clock and choose **Exit** to stop alerts.

## Updates and local data

The app checks GitHub when it starts and every six hours. Select **Check for updates** to check immediately. It verifies the download's SHA-256 digest and Ed25519 signature before replacing the EXE and restarting. You only need the EXE for a manual install. The separate `.sig` asset is for the updater.

Your WoW saves stay on your PC. The companion only reads them. It records desktop notification history in `%LOCALAPPDATA%\CraftCooldownAlert\notifications.txt` to avoid repeat alerts. Update the addon separately through CurseForge.

## Build from source

On Windows with Go 1.25 or later, run `./build.ps1 -Test` and `go vet ./...` from the `companion` directory. The single executable is written to `../dist/CraftCooldownAlert.exe`. See the [companion release guide](../.agents/skills/release/companion.md) for publishing and verification.
