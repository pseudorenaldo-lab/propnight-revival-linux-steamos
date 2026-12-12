# Technical notes

Everything the installer does, and why. Written for developers, contributors and for anyone building an official Linux / Steam Deck port of the Propnight Revival launcher.

All facts here were found by testing on real systems (openSUSE Tumbleweed with Wine 12, Steam Deck with portable Wine 11.23 staging). Wine bug numbers link to the upstream reports.

---

## Contents

- [The launcher in short](#the-launcher-in-short)
- [Minimum working setup](#minimum-working-setup)
- [Wine version](#wine-version)
- [Prefix setup, in order](#prefix-setup-in-order)
- [Registry keys](#registry-keys)
- [Environment when starting the launcher](#environment-when-starting-the-launcher)
- [Sandbox (lockdown)](#sandbox-lockdown)
- [What does not work](#what-does-not-work)
- [Installer internals](#installer-internals)
- [Downloads and checksums](#downloads-and-checksums)
- [Building the release ZIPs](#building-the-release-zips)
- [Testing](#testing)
- [Notes for an official port](#notes-for-an-official-port)

---

## The launcher in short

| Part | Details |
|---|---|
| `PropnightRevival.exe` | .NET Framework 4.8 WinForms app, single file (about 7 MB) |
| UI | Microsoft Edge WebView2 (Chromium, has its own TLS stack) |
| Network from .NET | update check, file downloads, game start → Windows **Schannel**, which Wine maps to the system's **GnuTLS** |
| Game start | runs `<game>\Propnight\Binaries\Win64\Propnight.exe` without arguments |
| Game files | the launcher replaces `steam_api64.dll` with a Steam emulator and installs the Revival mods (UE4SS based) |

Because the UI (WebView2) and the .NET network code use **different TLS stacks**, the login can work while the update check and PLAY fail. That is exactly what happened with Wine 11.0 (see [Wine version](#wine-version)).

---

## Minimum working setup

1. 64-bit Wine prefix, Wine 11.23 staging or Wine 12 (see below)
2. `winetricks -q dotnet48`
3. Windows version **win10** for the prefix (dotnet48 leaves it on win7)
4. `winetricks -q dxvk` (and `vkd3d` for DirectX 12)
5. WebView2 Evergreen Standalone x64 (`/silent /install`)
6. AppDefaults: `msedgewebview2.exe` → Windows version **win8**
7. AppDefaults: `Propnight.exe` → `dwmapi`, `xinput1_3`, `msacm32` = `native,builtin`
8. Start with `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--disable-gpu`
9. Point the launcher at the game folder (here as drive `G:`)

Every point below explains why.

---

## Wine version

| Wine | Result |
|---|---|
| 12.0-rc1 staging (openSUSE package) | ✅ works |
| 11.23 staging (Kron4ek build, amd64-wow64) | ✅ works on a Steam Deck: login, update check, matchmaking, hosting |
| 11.0 (Kron4ek build, amd64-wow64) | ❌ `Update check failed` / `Could not start`: `Unknown error "-2146893785"` |
| below 10 | not supported by the installer (falls back to the portable Wine) |

**The 11.0 error:** `-2146893785` = `0x80090327` = `SEC_E_CERT_UNKNOWN`, returned by Wine's Schannel while the .NET code connects to `files.propnightrevival.online`. System clock, CA bundle (`/etc/ssl/certs/ca-certificates.crt`) and GnuTLS (3.8.x, `libgnutls.so.30`) were all fine on the affected Deck, and plain HTTPS from Linux worked. Switching only the Wine build to 11.23 staging (same prefix, after `wineboot -u`) fixed it. The exact upstream change was not identified.

How it was diagnosed: run the launcher with `WINEDEBUG=+secur32,err+all,fixme-all` and look for `InitializeSecurityContextW` / `schan_handshake` lines and their hosts.

---

## Prefix setup, in order

| # | Step | Why |
|---|---|---|
| 1 | `wineboot -u` with `WINEDLLOVERRIDES="mscoree=;mshtml=;winemenubuilder.exe=d"` | creates the prefix without the Mono/Gecko popups; .NET replaces Mono anyway |
| 2 | disable `winemenubuilder.exe` | Windows installers must not create Linux menu entries or file associations |
| 3 | `winetricks -q dotnet48` | Wine Mono can't run the launcher |
| 4 | `winetricks -q win10` (fallback: registry `Version=win10`) | dotnet48 leaves the prefix on win7; the WebView2 installer needs win10 |
| 5 | `winetricks -q dxvk` (+ `vkd3d` if `zstd` exists) | fast DirectX on Vulkan for the game and WebView2 |
| 6 | WebView2 installer `/silent /install` | the launcher UI |
| 7 | registry fixes (next section) | black window, mod loader |
| 8 | copy `PropnightRevival.exe` to `C:\PropnightRevival\` | the launcher lives inside the prefix, not in the user's Downloads |
| 9 | lockdown, `G:` → game folder | sandbox, stable game path |

The installer opens drive `Z:` (the whole disk) only while the Windows installers run and removes it again afterwards, also when a step fails.

---

## Registry keys

```
HKCU\Software\Wine\DllOverrides
    winemenubuilder.exe = ""                     (disabled)

HKCU\Software\Wine
    Version      = win10
    ShowDotFiles = Y                             (hidden folders visible in file dialogs)

HKCU\Software\Wine\AppDefaults\msedgewebview2.exe
    Version = win8

HKCU\Software\Wine\AppDefaults\Propnight.exe\DllOverrides
    dwmapi    = native,builtin
    xinput1_3 = native,builtin
    msacm32   = native,builtin
```

**`msedgewebview2.exe` → win8:** on win10 WebView2 uses DirectComposition (`DCompositionCreateDevice`), which Wine doesn't implement. The launcher window stays black. [Wine bug 58921](https://bugs.winehq.org/show_bug.cgi?id=58921).

**`Propnight.exe` DLL overrides:** the Revival mod loader is a proxy DLL in the game's `Win64` folder. Wine prefers its builtin versions of these DLLs, so the mods never load and the game hangs at *"Initializing matchmaking"*. The override is set **only for `Propnight.exe`**, so no other program is affected.

---

## Environment when starting the launcher

`start.sh` exports:

| Variable | Value | Why |
|---|---|---|
| `WINEPREFIX` | the helper's prefix | own prefix, nothing shared |
| `WINE`, `WINESERVER` | portable Wine, or the system Wine found in `PATH` | |
| `WINEARCH` | `win64` | |
| `WINEDEBUG` | `-all` | quiet and a bit faster |
| `WINEDLLOVERRIDES` | `winemenubuilder.exe=d` | |
| `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` | `--disable-gpu` | otherwise the mouse cursor is invisible over the launcher. [Wine bug 58922](https://bugs.winehq.org/show_bug.cgi?id=58922). Only the launcher UI is rendered in software; the game still uses the GPU |
| `DXVK_HUD` | `fps` | small FPS counter in the game (optional) |

Before starting it runs `wineserver -k` (leftovers from the last run) and refuses a second instance. `gamemoderun` and MangoHud must **not** wrap the launcher; both bring the invisible cursor back.

---

## Sandbox (lockdown)

Wine normally maps `Z:` to `/` and links `Documents`, `Downloads`, `Desktop` etc. in the prefix to the user's home folder. The helper removes that:

- every entry in `prefix/dosdevices/` except `c:`, `g:` and the `*::` device entries
- every symlink under `drive_c/users/` that points outside the prefix (found with `find -type l`, including nested ones) is replaced by an empty folder
- `g:` → the Propnight folder in the Steam library

`start.sh` repeats the lockdown before the start and every 5 seconds for one minute, because a Wine update rebuilds the prefix right after start and would bring the links back.

This is a convenience barrier, not a security boundary: a Windows program can still use Linux paths through Wine if it really wants to. See `SAFETY-AND-PRIVACY.txt`.

---

## What does not work

| Approach | Problem |
|---|---|
| Steam's Play button / Proton | the game starts without the launcher's environment; Revival mods and login don't work |
| launcher inside a Proton prefix | `dotnet48` fails there |
| WebView2 with GPU rendering under Wine | invisible cursor (58922) |
| WebView2 with Windows version win10 | black window (58921) |
| portable Wine 11.0 | TLS error `0x80090327` in the launcher's .NET network code |
| GNOME Nautilus double-click on `.desktop` files | Nautilus doesn't launch them from folders; terminal fallback documented |

---

## Installer internals

- One bash script (bash 4.4+), `set -u`, `set -o pipefail`, `umask 077`, pure ASCII, shellcheck clean.
- 13 steps with a progress window (zenity) or terminal output; `--no-gui` forces the terminal.
- Finished steps are remembered in `state/` (`prefix`, `dotnet48`, `dxvk`), so a second run repairs instead of reinstalling.
- `state/wine-mode` (`system` / `portable`): switching mode asks and rebuilds the prefix.
- `state/portable-wine` names the portable Wine archive. An older portable Wine is replaced and the prefix updated with `wineboot -u` (no .NET reinstall, login kept).
- winetricks runs with `W_CACHE` inside the helper folder, so its downloads are removed on uninstall.
- Temporary files live in `cache/tmp` and are removed after every run, also after a failure (trap on EXIT/INT/TERM/HUP).
- Read-only systems (SteamOS, Bazzite, Fedora Atomic, `/run/ostree-booted`) never get package installs; they always use the portable Wine.
- **Uninstall safety:** the install folder must be named `propnight-revival-linux`, must not be a symlink and must contain the marker file `.created-by-propnight-revival-installer`. Menu and desktop files are only removed if they contain the helper's path. Otherwise nothing is deleted.

---

## Downloads and checksums

| What | From | Check |
|---|---|---|
| Portable Wine 11.23 staging | `github.com/Kron4ek/Wine-Builds/releases/download/11.23/wine-11.23-staging-amd64-wow64.tar.xz` | SHA-256 `fc14d129e6c8944b2f0bfe92740ca114ddfd4c6c4b513703fb7eff6b050fcfc8` |
| winetricks 20260125 | `raw.githubusercontent.com/Winetricks/winetricks/20260125/src/winetricks` | SHA-256 `431f82fc74000e6c864409f1d8fb495d696c03928808e3e8acffc45179312a7b` |
| WebView2 Evergreen Standalone x64 | `go.microsoft.com/fwlink/?linkid=2124701` | HTTPS only, final host must be `*.microsoft.com`, `*.msedge.net` or `*.windowsupdate.com`, PE header, size > 50 MB |
| .NET 4.0 / 4.8, DXVK, VKD3D | by winetricks from Microsoft / GitHub | winetricks' own checksums |

The WebView2 link always points to the newest build, so it can't be pinned to one checksum.

To update the portable Wine: change `WINE_PORTABLE_NAME`, `WINE_PORTABLE_FILE`, `WINE_PORTABLE_URL` and `WINE_PORTABLE_SHA256` at the top of the script. Existing installs pick it up on the next run.

---

## Building the release ZIPs

```bash
bash build-zips.sh
```

Creates `dist/propnight-revival-linux.zip` and `dist/propnight-revival-steamos.zip`. Both contain the same installer and documents; only the step-by-step guide differs. Blocks in `README.md` between `<!-- repo-only:start -->` and `<!-- repo-only:end -->` are removed from the packaged README.

---

## Testing

What was tested before release:

- **Real systems:** openSUSE Tumbleweed (full chain), Steam Deck (full chain in Desktop Mode, incl. matchmaking and hosting).
- **Simulated runs with stub `wine`/`winetricks`/`curl`:** SteamOS with the game on an SD card, Linux with system Wine, forced portable mode, tampered Wine download (stops, nothing kept), no consent (no trace left), repair run, Wine 11.0 → 11.23 update, wine-mode switch, launcher still running, uninstall (only own files, foreign folder / symlink / foreign menu file kept, home folder unchanged afterwards).
- **Setup window:** every zenity window rendered and checked on a virtual display.

---

## Notes for an official port

If the launcher ever gets an official Linux / Steam Deck build or setup, these are the parts worth taking over:

1. **Wine 11.23 staging or newer** (or a Proton-like build of that age). Older builds can fail the .NET TLS connections.
2. The two **AppDefaults** fixes (`msedgewebview2.exe` win8, `Propnight.exe` DLL overrides).
3. `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--disable-gpu` for the launcher only.
4. A **separate prefix** per user with .NET 4.8 and WebView2 preinstalled.
5. Optional: the lockdown, so the launcher only sees its own prefix and the game.

Things that would make Linux support easier on the launcher side:
- an option to choose the game folder by a Linux path (or accept `Z:\...`), so no drive mapping is needed
- a log file with the full .NET exception text for network errors (the popup only shows the HRESULT)
- WebView2 rendering that doesn't depend on DirectComposition

The code is MIT licensed: copy, change and ship it; keep the license notice.
