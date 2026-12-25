# Craft Cooldown Alert for Windows

See which character can craft next and what you could earn after materials and auction fees, even with World of Warcraft closed. This optional desktop app reads the timers saved by the [Craft Cooldown Alert addon](../README.md) for WoW Forever.

**[Download for Windows x64](https://github.com/itsbreaded/CraftCooldownAlert/releases/download/companion-v2.0.0/CraftCooldownAlert.exe)** · [What's new in 2.0.0](https://github.com/itsbreaded/CraftCooldownAlert/releases/tag/companion-v2.0.0) · [Get the addon](https://www.curseforge.com/wow/addons/craft-cooldown-alert)

![Dashboard showing three ready crafts and eight upcoming cooldowns across sample characters, with per-recipe profit estimates](../docs/screenshots/companion/dashboard.png)

**Already running 1.x?** Choose **Check for updates** to switch to the smaller native Windows app in place. Your settings, market and alert history carry over.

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

**Last WoW save** shows when WoW last wrote the data. The app watches the account folder for changes. While hidden in the tray, it pauses countdown redraws and sets a timer for the next deadline. **Refresh** reads the file immediately. If a new craft is missing, use `/reload` in WoW first.

## Compare crafting profits

Select **US / Normal / Alliance** to change the default market. Choose a region, realm type and auction house, then click **Apply**. The app remembers your choice and uses that market for all tracked characters.

![Market picker with US and EU regions, four realm types, and Alliance, Horde and Blackwater auction houses](../docs/screenshots/companion/market.png)

Hover over a recipe's **Est. profit** to see its sale value, reagent quantities, material costs and auction cut. Click the amount to keep the breakdown open. Click it again to dismiss it.

![Arcanite example with prices for Arcane Crystal and Thorium Bar, the 5% auction fee and net profit](../docs/screenshots/companion/profit.png)

In this example, selling an Arcanite Bar for **24g 99s 98c** would leave **7g 70s 36c** after subtracting **16g 04s 63c** for materials and **1g 24s 99c** for the auction fee.

- **Ready profit** adds up profitable crafts available now, including silent ones. **All profitable crafts** also includes upcoming cooldowns. Both count one craft per tracked row. Losses appear in red and missing estimates appear as `--`. Neither contributes to the totals.
- Prices come from [forever-gold.de](https://forever-gold.de/en/developers). The app checks the selected market on launch and hourly. **Refresh** also checks prices if at least five minutes have passed. The time below the source is the market snapshot time. If a fetch fails, the app labels cached prices stale and retries after five minutes.
- The estimate uses the lowest listed unit prices for the output and all consumed reagents, even ones you already own. It subtracts the market fee of 5% for Alliance or Horde and 15% for Blackwater. Actual sale prices and available quantities can change. Estimates exclude lost deposits from unsuccessful auctions.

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

The companion uses C++20, Win32 and GDI. Install the Visual Studio C++ build tools with MSVC x64 and the Windows SDK. From the companion directory, run `./build.ps1 -Test` in PowerShell. The build writes a single, statically linked application to `../dist/CraftCooldownAlert.exe`. No extra runtime installation is required.

The first build downloads [yyjson](https://github.com/ibireme/yyjson) and [Monocypher](https://monocypher.org/) sources, checks their pinned SHA-256 hashes and caches them in `%LOCALAPPDATA%\CraftCooldownAlert-build\sources`. The cache can be deleted after building. Node.js is only used for signing releases on GitHub. See the [companion release guide](../.agents/skills/release/companion.md) for publishing and verification.
