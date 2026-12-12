# Propnight Revival on Linux and SteamOS

A one-click setup that gets the **Propnight Revival launcher** running on **Linux** and on **SteamOS (Steam Deck)**: launcher, login, update check, matchmaking, hosting and game start, with desktop shortcuts and a locked-down Wine environment.

> **Fan-made test version - no guaranteed functionality.**
>
> **Unofficial.** This is a community helper. It is not made by, endorsed by or affiliated with the Propnight Revival team, Fntastic, MyTona or Valve. Please don't ask the Revival team for Linux support; they don't offer it.

<!-- repo-only:start -->
## Which download do I need?

Get the ready ZIP from the **[Releases](../../releases/latest)** page (on the right side of this page):

| Your device | Download | Guide inside the ZIP |
|---|---|---|
| Linux PC or laptop (openSUSE, Fedora, Ubuntu, Arch, Mint ...) | **`propnight-revival-linux.zip`** | `STEP-BY-STEP-GUIDE-LINUX.txt` |
| Steam Deck or another SteamOS device | **`propnight-revival-steamos.zip`** | `STEP-BY-STEP-GUIDE-STEAMOS.txt` |

Both ZIPs contain the same installer. It detects your system by itself. Only the step-by-step guide is different.

Don't download the green **Code** button unless you want the source; the release ZIPs are the easy way.

<!-- repo-only:end -->
**Start here:**
- Linux: read `STEP-BY-STEP-GUIDE-LINUX.txt`
- Steam Deck / SteamOS: read `STEP-BY-STEP-GUIDE-STEAMOS.txt`
- Something broken? Give `AI-HELP.txt` to an AI assistant together with your error.
- Safety, privacy and disclaimer: `SAFETY-AND-PRIVACY.txt`

---

## Contents

- [What you get](#what-you-get)
- [What you need](#what-you-need)
- [Install on Linux](#install-on-linux)
- [Install on the Steam Deck](#install-on-the-steam-deck)
- [The setup window, step by step](#the-setup-window-step-by-step)
- [First launch](#first-launch)
- [Playing from Steam Deck Gaming Mode](#playing-from-steam-deck-gaming-mode)
- [Everyday use](#everyday-use)
- [How it works](#how-it-works)
- [Linux vs. SteamOS](#linux-vs-steamos)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Options](#options)
- [Updating, repairing, uninstalling](#updating-repairing-uninstalling)
- [Where files go](#where-files-go)
- [Tested on](#tested-on)
- [Reporting a problem](#reporting-a-problem)
- [Safety, privacy, license](#safety-privacy-license)
- [Credits](#credits)

---

## What you get

Every ZIP contains:

| File | What it is |
|---|---|
| `Install Propnight Revival.desktop` | **Double-click to install.** Opens a terminal and the setup window. |
| `Uninstall Propnight Revival.desktop` | **Double-click to remove everything again.** Asks once, then deletes everything the installer made, and nothing else. |
| `install-propnight-revival.sh` | The installer itself. One readable bash script with comments. |
| `STEP-BY-STEP-GUIDE-LINUX.txt` or `STEP-BY-STEP-GUIDE-STEAMOS.txt` | Simple guide for your system, no experience needed. |
| `AI-HELP.txt` | Everything an AI assistant needs to help you fix a problem. |
| `SAFETY-AND-PRIVACY.txt` | What the script changes, what it downloads, privacy, disclaimer. |
| `README.md` | This file. |
| `LICENSE` | MIT license. |

<!-- repo-only:start -->
This repository additionally contains:

| File | What it is |
|---|---|
| `build-zips.sh` | Builds the two release ZIPs into `dist/` |
| `CHANGELOG.md` | What changed in each version |
| `docs/TECHNICAL-NOTES.md` | Every fix in detail, for developers and for an official port |

<!-- repo-only:end -->
The ZIPs do **not** contain the Propnight Revival launcher or any game files. You download the launcher yourself from the official source.

---

## What you need

- **Propnight installed through Steam** (any Steam library folder, also a microSD card).
- **`PropnightRevival.exe`** from the **official** Propnight Revival website or Discord. Never use a launcher from anywhere else.
- A 64-bit Linux desktop or a Steam Deck with a working graphics driver (Vulkan).
- About **3 GB** free space and an internet connection for the first setup.
- 10 minutes of your time and 10 to 30 minutes of waiting.

You **don't** need to install Wine, winetricks, Proton settings or anything else yourself:
- If your Linux already has **Wine 10 or newer**, it's used.
- Otherwise the script downloads a **portable Wine 11.23 (staging)** into its own folder. No admin password, no system changes. This is always the case on SteamOS.

---

## Install on Linux

1. Download `propnight-revival-linux.zip` and `PropnightRevival.exe`. Leaving both in **Downloads** is easiest. The installer also finds the exe on the Desktop or in your home folder, or lets you pick it.
2. **Extract the ZIP first** (right-click → *Extract here*). Don't run anything from inside the ZIP.
3. Open the extracted folder and **double-click `Install Propnight Revival`**.
   - KDE: if it asks whether to run it, choose **Execute**.
   - Nothing happens (GNOME doesn't start these files)? Open a terminal, type `bash ` (with a space), drag `install-propnight-revival.sh` into the terminal (KDE: choose *Paste Location*) and press Enter.
4. Click through the [setup window](#the-setup-window-step-by-step).
5. Your password is only asked if you agree to install an optional package the installer offers. It always shows what and why first. You can say no; everything still works.
6. Wait until **All done!** appears, then go to [First launch](#first-launch).

Run it as your **normal user**, never with `sudo`. The script refuses to run as root.

---

## Install on the Steam Deck

1. **Switch to Desktop Mode:** press the STEAM button → *Power* → *Switch to Desktop*.
   - Mouse: right trackpad. Left click: R2. Right click: L2. Keyboard: STEAM + X.
2. Download `propnight-revival-steamos.zip` and `PropnightRevival.exe` (no browser yet? *Discover* → search *Firefox* → *Install*).
3. Open **Dolphin** (folder icon) → *Downloads* → right-click the ZIP → *Extract* → *Extract archive here*.
4. Open the folder `propnight-revival-steamos` and **double-click `Install Propnight Revival`** → *Execute*.
   - Doesn't start? App menu → *System* → *Konsole*, then type:
     ```bash
     bash ~/Downloads/propnight-revival-steamos/install-propnight-revival.sh
     ```
5. Click through the [setup window](#the-setup-window-step-by-step). **No password is ever needed** on the Steam Deck, and nothing in SteamOS is changed.
6. Keep the charger plugged in and don't let the Deck sleep while it works (10 to 30 minutes).
7. When **All done!** appears, do the [first launch](#first-launch) in Desktop Mode. After that you can also [play from Gaming Mode](#playing-from-steam-deck-gaming-mode).

SteamOS updates don't touch the setup, because everything lives in your home folder.

---

## The setup window, step by step

| Window | What to do |
|---|---|
| **Welcome** | Shows what will happen. Click **Next**. |
| **Please read before you install** | Short notice: fan-made test version, no warranty, what gets downloaded, privacy. Tick **I have read this and want to continue**, click **Install**. |
| **Progress** ("Step X of 13") | Just wait. More details scroll by in the terminal window behind it. Small Windows installer windows may pop up; don't close them. It may look stuck for a few minutes; it isn't. |
| **Install now?** (Linux only, sometimes) | An optional package (icon tools or the Vulkan driver check). You decide. |
| **Which one?** | You have more than one `PropnightRevival.exe`. The newest is selected. Click **OK**. |
| **Select PropnightRevival.exe** | It couldn't find the launcher. Pick the file and click **OK**. |
| **Rebuild it now?** | Only if you switch between system Wine and portable Wine. The Wine setup is rebuilt; you log in again. |
| **Setup stopped** | Something went wrong. The window says what and where the log is. Nothing dangerous happened. Start the installer again; still stuck → [Troubleshooting](#troubleshooting). |
| **All done!** | Shows how to play. Click **OK**, then press Enter in the terminal. |

No `zenity` on your system or no screen? The same steps run in the terminal (type `y` + Enter).

---

## First launch

1. Start **Propnight Revival** from the desktop icon or the app menu.
2. If the launcher asks for the Propnight folder: pick drive **`G:\`** → **Use this folder** (or type `G:\` into the *File name* field). `G:` is your Steam copy of Propnight, wherever it is installed, also on an SD card.
3. Log in. The launcher may update the game files (Revival mods). Wait until it says **Ready to play**.
4. Press **Play**.

---

## Playing from Steam Deck Gaming Mode

Do the first launch in Desktop Mode first. Then, still in Desktop Mode:

1. Open Steam → *Games* → *Add a Non-Steam Game to My Library...* → *Browse...*
2. Set the file type to *All Files*. The folder is hidden, so type or paste this path into the file name field:
   ```
   /home/deck/.local/share/propnight-revival-linux/start.sh
   ```
3. *Add Selected Programs*. In your library: right-click the new entry → *Properties* → rename it to *Propnight Revival*.
4. **Do not** turn on *Compatibility* / Proton for it. `start.sh` already uses the right Wine.
5. Back to Gaming Mode: double-click *Return to Gaming Mode* on the desktop.

Gaming Mode is **not confirmed yet** by a tester. Please report if it works for you.

---

## Everyday use

- **Play:** desktop or app menu → **Propnight Revival** → **Play**.
- **Close and start again:** works normally. Leftovers from the last run are cleaned up automatically on every start.
- **Stuck game or launcher:** app menu → **Propnight Revival - Force close** (also closes Propnight if it was started from Steam).
- **Always start the game from the launcher**, not with Steam's Play button. The Revival mods need the launcher's environment. Steam won't show the game as running; that's expected.
- **FPS counter:** the small number in the top-left corner. To hide it, delete the line `export DXVK_HUD=fps` in `~/.local/share/propnight-revival-linux/start.sh`.

**Recommended in-game settings** (laptops, Steam Deck, integrated graphics):
- **DirectX 11** (much faster under Linux; restart the game after changing it)
- render scaling 75–80 %, FPS limit 60 (Steam Deck: 40–60)
- anti-aliasing low or medium
- your screen's real aspect ratio and resolution (Steam Deck: 16:10, 1280×800)

---

## How it works

The launcher is a Windows .NET app with a built-in web view (Microsoft WebView2). Under Linux it needs a few fixes that this script applies automatically:

1. **Wine.** Your system's Wine 10+ or a portable Wine 11.23 staging (from [Kron4ek/Wine-Builds](https://github.com/Kron4ek/Wine-Builds), checked against a fixed SHA-256).
2. **winetricks** in a fixed version (20260125), also checked against a fixed SHA-256.
3. A **separate Wine prefix** just for the launcher. Your `~/.wine` and Steam's Proton prefixes are not touched.
4. **.NET Framework 4.8**, because Wine's built-in Mono can't load the launcher.
5. **DXVK** and **VKD3D** for fast DirectX on Vulkan. VKD3D is skipped if `zstd` is missing; it's only needed for DirectX 12.
6. **Microsoft Edge WebView2 Runtime**, for the launcher's interface.
7. **Fixes:**
   - WebView2 is told it runs on Windows 8. Otherwise the window stays black ([Wine bug 58921](https://bugs.winehq.org/show_bug.cgi?id=58921)).
   - The launcher runs with `--disable-gpu` for WebView2, which keeps the mouse cursor visible ([Wine bug 58922](https://bugs.winehq.org/show_bug.cgi?id=58922)). The game itself still uses your GPU.
   - `dwmapi`, `xinput1_3` and `msacm32` are loaded from the game folder **for `Propnight.exe` only**. The Revival mod loader hooks in through them; without this the game hangs at *"Initializing matchmaking"*.
   - The portable Wine is **11.23 staging**. Wine 11.0 failed the launcher's connection to its file server (error `-2146893785`).
8. **Sandbox.** Windows programs normally only see `C:` (the prefix) and `G:` (the game). Wine's links into your home folder are removed and re-checked on every start.
9. **Shortcuts:** `start.sh`, `stop.sh`, menu entries and a desktop icon.

<!-- repo-only:start -->
All details (registry keys, environment variables, order of steps, why each fix is needed): [`docs/TECHNICAL-NOTES.md`](docs/TECHNICAL-NOTES.md).

<!-- repo-only:end -->
---

## Linux vs. SteamOS

| | Linux | SteamOS / Steam Deck |
|---|---|---|
| Wine | your Wine 10+ if present, otherwise portable | always portable 11.23 staging |
| Admin password (sudo) | only if *you* agree to install an offered package | never |
| System changes | only packages you approve | none |
| Gaming Mode | – | add `start.sh` as a Non-Steam Game |

Other read-only systems (Bazzite, Fedora Atomic, ostree-based) are detected too and use the portable Wine.

---

## Troubleshooting

All setup output goes to `~/.local/share/propnight-revival-linux/install.log`.
**Easiest way to get help:** give `AI-HELP.txt`, your error and the log (with your user name replaced) to an AI assistant.

| Problem | Fix |
|---|---|
| Double-click does nothing | Open a terminal and run `bash install-propnight-revival.sh` in the extracted folder. |
| "Setup stopped" window | Read the message, start the installer again. Finished steps are skipped. |
| Launcher window is **black** | Run the installer again. If you use your system Wine, try `--portable`. |
| **Mouse cursor invisible** in the launcher | Start it with the shortcut. Don't use GameMode (`gamemoderun`) or MangoHud with the launcher. |
| Red popups **"Update check failed" / "Could not start"**, `Unknown error "-2146893785"` | Your Wine is too old (e.g. the portable Wine 11.0 of an earlier helper version). Get the newest ZIP and run the installer again: it updates the portable Wine and keeps your setup and login. With system Wine older than 12: run it with `--portable`. |
| Game hangs at **"Initializing matchmaking"** | Start the game from the launcher, not from Steam. After a Steam update, start the launcher once. |
| Launcher can't find the game / no `G:` | Install Propnight in Steam, run the installer again. In the launcher: settings (gear icon) → `G:\`. |
| Game won't close | App menu → **Propnight Revival - Force close**. |
| Game is slow | DirectX 11, lower render scaling, charger plugged in. |
| "Download check failed … wrong SHA-256" | The file didn't match. Try again later; **don't work around it**. |
| "WebView2 download was redirected to an unexpected server" | Stopped for safety. Try again later. |
| Old Wine on Debian/Ubuntu | Run with `--portable`, no need to update anything. |
| "The Propnight Revival launcher or the game is still running" | The installer won't change anything while they run. Close them (or use *Force close*) and start again. |

---

## FAQ

**Is this official?**
No. It's a fan-made community helper. The Revival team doesn't provide Linux support.

**Does it change my launcher or game files?**
No. It never edits the launcher. The launcher itself puts the Revival mod files into your game folder, exactly like on Windows.

**Why not just use Proton / Steam's Play button?**
The launcher and the Revival mods need .NET, WebView2 and a few special settings that Proton doesn't have. Starting through Proton doesn't work; the helper uses its own Wine setup instead.

**Is it safe?**
It runs without admin rights, downloads only from fixed official sources over HTTPS, checks Wine and winetricks against fixed checksums, and hides your personal files from Windows programs. The script is plain text, so anyone can read it. Details and honest limits: `SAFETY-AND-PRIVACY.txt`.

**Does it collect data?**
No. Nothing is sent anywhere by the helper.

**Will a SteamOS or Linux update break it?**
SteamOS updates don't touch it. If something breaks after a big update, run the installer again; it repairs the setup.

**Where is my launcher login stored?**
Inside the helper's own Wine setup (`~/.local/share/propnight-revival-linux/prefix`). Uninstalling removes it.

**How do I get rid of everything?**
Double-click `Uninstall Propnight Revival`. See [Updating, repairing, uninstalling](#updating-repairing-uninstalling).

---

## Options

```
bash install-propnight-revival.sh                     install or repair
bash install-propnight-revival.sh --exe FILE          use this PropnightRevival.exe
bash install-propnight-revival.sh --game-dir DIR      use this Propnight folder (must contain Propnight/Binaries/Win64)
bash install-propnight-revival.sh --portable          use the portable Wine (default on SteamOS)
bash install-propnight-revival.sh --system-wine       use your distro's Wine
bash install-propnight-revival.sh --no-sandbox        keep Wine's access to your whole disk
bash install-propnight-revival.sh --yes               accept the notice and answer yes to everything
bash install-propnight-revival.sh --no-gui            terminal only, no setup window
bash install-propnight-revival.sh --uninstall         remove everything this script made
bash install-propnight-revival.sh --help
```

---

## Updating, repairing, uninstalling

- **Repair or update:** run the installer again. Finished steps are skipped. An older portable Wine is replaced automatically.
- **New launcher version:** it normally updates itself. To install one by hand: `--exe /path/to/PropnightRevival.exe`.
- **Uninstall / back to the start:** double-click **`Uninstall Propnight Revival`** (or run `bash install-propnight-revival.sh --uninstall`). It asks once, then removes **only what the installer created**: it checks a marker file in its own folder and refuses to delete a folder that isn't its own or is a link elsewhere. It removes the Wine setup with the launcher and its saved login, the portable Wine, winetricks, **all downloads** (.NET, WebView2, DXVK ...), the scripts, the log and all shortcuts. Nothing else in your home folder is touched.
  Left on purpose: packages you agreed to install, a Non-Steam Game entry you added yourself, and the Revival files the launcher put into your game folder. To get the original game files back: *Steam → Propnight → Properties → Installed Files → Verify integrity of game files*.

---

## Where files go

| Path | Contents |
|---|---|
| `~/.local/share/propnight-revival-linux/` | Everything: prefix, portable Wine, winetricks, scripts, icon, log, all downloads |
| `~/.local/share/applications/propnight-revival*.desktop` | Menu entries |
| your desktop folder: `propnight-revival.desktop` | Desktop shortcut |

If `XDG_DATA_HOME` is set, that folder is used instead of `~/.local/share`.

---

## Tested on

| System | Result |
|---|---|
| **openSUSE Tumbleweed**, KDE Plasma, Wayland, system Wine 12, Intel laptop graphics | ✅ launcher, login, game start, menu |
| **Steam Deck (SteamOS)**, portable Wine 11.23 staging, Desktop Mode (community tester) | ✅ launcher, login, update check, game start, **matchmaking, hosting**, closing and starting again |
| Steam Deck Gaming Mode | ❔ not confirmed yet |
| Steam Deck with portable Wine **11.0** (earlier helper version) | ❌ error `-2146893785`, fixed by 11.23 |
| GNOME (Nautilus) | ⚠️ double-click doesn't start `.desktop` files from folders; use the terminal way |

The script's logic is also tested in simulated environments (SteamOS with the game on an SD card, Linux with system Wine, forced portable mode, tampered downloads, repair runs, Wine update from 11.0, sandboxing, uninstall, paths with spaces) and the setup window with real zenity windows.

The portable Wine uses common 64-bit system libraries (graphics, fonts, TLS). Desktop systems and SteamOS have them; very minimal systems may not.

---

## Reporting a problem

<!-- repo-only:start -->
Open an **[issue](../../issues)** here or ask in the community Discord thread.
<!-- repo-only:end -->
Please include:
- your system (e.g. *Steam Deck*, *Fedora 41 KDE*)
- what you did and the exact error text (a screenshot helps)
- the end of `~/.local/share/propnight-revival-linux/install.log` (replace your user name)

Don't post passwords, your launcher login or your friend code.

---

## Safety, privacy, license

See `SAFETY-AND-PRIVACY.txt` for the full text. In short:
- No root, no telemetry, no personal data collected or sent.
- Downloads come only from fixed official sources over HTTPS. Wine and winetricks are checked against fixed SHA-256 sums.
- Windows programs normally only see the game folder, not your files. Wine is not a perfect security wall; limits are listed in `SAFETY-AND-PRIVACY.txt`.
- Provided **"as is", without warranty**, use at your own risk. Licensed under the **MIT License** (`LICENSE`). Anyone, including the Revival team, may use and adapt this code; just keep the license notice.

---

## Credits

- The **Propnight Revival** team for keeping the game alive
- [Wine](https://www.winehq.org/) and [Kron4ek/Wine-Builds](https://github.com/Kron4ek/Wine-Builds) for the portable Wine
- [winetricks](https://github.com/Winetricks/winetricks), [DXVK](https://github.com/doitsujin/dxvk), [VKD3D-Proton](https://github.com/HansKristian-Work/vkd3d-proton)
- The community tester who tried it on a Steam Deck and found the Wine 11.0 problem
