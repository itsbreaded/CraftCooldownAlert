# Craft Cooldown Alert

A World of Warcraft: Forever addon that flashes the screen red and posts a chat message whenever any profession cooldown you track becomes ready.

## Features

- Tracks known profession cooldowns (Tailoring, Alchemy, Leatherworking, item-based cooldowns such as the Salt Shaker, and the classic transmutes).
- Detects your known recipes and profession skill ranks, so only cooldowns you can actually use are alerted.
- Screen flash plus a chat announcement when one or more cooldowns finish.
- `/cca` window listing every tracked cooldown with its remaining time; untick anything you do not want to see. Settings and window position are saved per character.
- Survives client restarts and 32-bit cooldown timer wraps.

## Installation

### WowUp (recommended)

Search for **Craft Cooldown Alert** in WowUp's Get Addons tab (with your WoW Forever client selected), or use **Install from URL** with this repository's address. WowUp installs from the latest GitHub release and keeps it updated automatically.

### Manual

Download the `CraftCooldownAlert-<version>.zip` from the [latest release](../../releases/latest) and extract the `CraftCooldownAlert` folder into:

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

Tag a commit with `v<MAJOR.MINOR.PATCH>` matching `## Version:` in `CraftCooldownAlert.toc` and push the tag. The GitHub Actions workflow validates the version, zips the addon folder, and publishes a GitHub release with the zip and `release.json`.

## License

[MIT](LICENSE)
