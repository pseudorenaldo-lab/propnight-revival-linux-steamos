#!/usr/bin/env bash
# Propnight Revival launcher setup for Linux
# Unofficial community helper. Not made by or affiliated with the Propnight Revival team.
#
# Usage:
#   ./install-propnight-revival.sh                     install or repair (finds everything itself)
#   ./install-propnight-revival.sh --exe FILE          use this PropnightRevival.exe
#   ./install-propnight-revival.sh --game-dir DIR      use this Propnight folder
#   ./install-propnight-revival.sh --portable          use the bundled portable Wine (default on SteamOS)
#   ./install-propnight-revival.sh --system-wine       use the Wine from your distro instead
#   ./install-propnight-revival.sh --no-sandbox        keep wine's access to your whole disk
#   ./install-propnight-revival.sh --yes               accept the notice and answer yes to everything
#   ./install-propnight-revival.sh --no-gui            terminal only, no setup window
#   ./install-propnight-revival.sh --uninstall         remove everything this script made
#   ./install-propnight-revival.sh --help
#
# What it does, in order:
#   1. picks Wine: your distro's Wine 10+ if present, otherwise a portable Wine
#      (checked against a fixed SHA-256, no admin rights needed; always on SteamOS)
#   2. finds PropnightRevival.exe and your Steam copy of Propnight
#   3. builds a separate wine prefix just for the launcher
#   4. adds .NET 4.8, DXVK/VKD3D and the WebView2 runtime
#   5. applies the wine fixes the launcher and the revival mods need
#   6. locks the prefix down so windows programs only see the game folder
#   7. creates start/stop scripts plus menu and desktop shortcuts
#
# Nothing outside ~/.local/share/propnight-revival-linux, ~/.local/share/applications
# and your desktop shortcut is changed, apart from packages you agree to install.
#
# Privacy: this script collects and sends no personal data and has no telemetry.
# It only downloads software (from your distro's package servers, Microsoft and GitHub).
# The log file stays on your computer.
#
# License: MIT (see LICENSE). Provided "as is", without warranty of any kind.
# Use at your own risk.

set -u
set -o pipefail
umask 077

if [ -z "${BASH_VERSINFO:-}" ] || [ "${BASH_VERSINFO[0]}" -lt 4 ] || { [ "${BASH_VERSINFO[0]}" -eq 4 ] && [ "${BASH_VERSINFO[1]}" -lt 4 ]; }; then
    echo "This script needs bash 4.4 or newer." >&2
    exit 1
fi

readonly APP_NAME="Propnight Revival"
readonly APP_ID="propnight-revival"
readonly STEAM_APP_ID="1549180"
readonly WEBVIEW2_URL="https://go.microsoft.com/fwlink/?linkid=2124701"
readonly GAME_DRIVE="g:"

# pinned downloads: the files must match these SHA-256 sums exactly
# 11.0 failed the launcher's file server connection (0x80090327), 11.23 staging works on a Steam Deck
readonly WINE_PORTABLE_NAME="11.23 (staging)"
readonly WINE_PORTABLE_FILE="wine-11.23-staging-amd64-wow64.tar.xz"
readonly WINE_PORTABLE_URL="https://github.com/Kron4ek/Wine-Builds/releases/download/11.23/$WINE_PORTABLE_FILE"
readonly WINE_PORTABLE_SHA256="fc14d129e6c8944b2f0bfe92740ca114ddfd4c6c4b513703fb7eff6b050fcfc8"
readonly WINETRICKS_VERSION="20260125"
readonly WINETRICKS_URL="https://raw.githubusercontent.com/Winetricks/winetricks/$WINETRICKS_VERSION/src/winetricks"
readonly WINETRICKS_SHA256="431f82fc74000e6c864409f1d8fb495d696c03928808e3e8acffc45179312a7b"

# the spec says to ignore a relative XDG_DATA_HOME
case "${XDG_DATA_HOME:-}" in
    /*) DATA_HOME="$XDG_DATA_HOME" ;;
    *)  DATA_HOME="$HOME/.local/share" ;;
esac
readonly DATA_HOME
readonly INSTALL_DIR="$DATA_HOME/propnight-revival-linux"
readonly PREFIX="$INSTALL_DIR/prefix"
readonly CACHE_DIR="$INSTALL_DIR/cache"
readonly STATE_DIR="$INSTALL_DIR/state"
readonly LOG="$INSTALL_DIR/install.log"
readonly APPS_DIR="$DATA_HOME/applications"
readonly LAUNCHER_DIR="$PREFIX/drive_c/PropnightRevival"
readonly LAUNCHER_EXE="$LAUNCHER_DIR/PropnightRevival.exe"
readonly PORTABLE_DIR="$INSTALL_DIR/wine"
readonly TOOLS_DIR="$INSTALL_DIR/tools"

EXE_ARG=""
GAME_DIR_ARG=""
ASSUME_YES=0
SANDBOX=1
MODE="install"
WINE_MODE=""
WINE_BIN=""
WINETRICKS_BIN=""
TMP_DIRS=()
Z_OPEN=0
USE_GUI=1
GUI=0
GUI_OPEN=0
STEP_NO=0
readonly STEP_TOTAL=13
readonly GUI_TITLE="Propnight Revival - Linux Helper (fan-made, test phase)"
readonly MARKER=".created-by-propnight-revival-installer"

# ---------- output ----------

if [ -t 1 ]; then
    C_BLUE=$'\e[1;34m'; C_GREEN=$'\e[1;32m'; C_YELLOW=$'\e[1;33m'; C_RED=$'\e[1;31m'; C_OFF=$'\e[0m'
else
    C_BLUE=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_OFF=""
fi

# ----- setup window (zenity) -----
# zenity ships with SteamOS and most desktops. without it everything stays in the terminal.
gui_init() {
    [ "$USE_GUI" -eq 1 ] || return 0
    { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } || return 0
    command -v zenity >/dev/null 2>&1 || return 0
    GUI=1
}

# zenity can't read non-ASCII text without a UTF-8 locale, so make sure it has one
ZEN_LOCALE=""
case "$(locale charmap 2>/dev/null)" in
    UTF-8|utf8) ;;
    *) ZEN_LOCALE="C.UTF-8" ;;
esac

zen() {
    LC_ALL="${ZEN_LOCALE:-${LC_ALL:-}}" zenity --title="$GUI_TITLE" --width=600 "$@" 2>/dev/null
}

# zenity reads pango markup, so plain text (paths, messages) must be escaped
gui_esc() {
    # zenity also eats one level of backslashes, so double them
    printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

# dark-red Propnight style header, used on top of every window
readonly ACCENT="#E5484D"
readonly MUTED="#8A8F98"
GUI_HEAD="<span size=\"xx-large\" weight=\"bold\" foreground=\"$ACCENT\">PROPNIGHT REVIVAL</span>
<span foreground=\"$MUTED\">Linux / SteamOS Helper  &#xB7;  fan-made  &#xB7;  test phase  &#xB7;  no guaranteed functionality</span>
"

# zen_box TYPE TITLE BODY  (BODY is already markup)
zen_box() {
    local kind="$1" title="$2" body="$3"; shift 3
    zen "--$kind" --no-wrap "$@" --text="$GUI_HEAD
<span size=\"large\" weight=\"bold\">$title</span>

$body"
}

gui_send() {
    [ "$GUI_OPEN" -eq 1 ] && printf '%s\n' "$1" >&3 2>/dev/null
    return 0
}

gui_progress_open() {
    [ "$GUI" -eq 1 ] || return 0
    # cancel in the window ends this script, the exit trap cleans up
    exec 3> >(LC_ALL="${ZEN_LOCALE:-${LC_ALL:-}}" zenity --progress --title="$GUI_TITLE" \
        --width=600 --percentage=0 --auto-kill --auto-close \
        --text="Starting...  (details are shown in the terminal window)" 2>/dev/null)
    GUI_OPEN=1
}

gui_progress_close() {
    if [ "$GUI_OPEN" -eq 1 ]; then
        gui_send "100"
        exec 3>&-
        GUI_OPEN=0
        sleep 0.5
    fi
}

step() {
    printf '\n%s==>%s %s\n' "$C_BLUE" "$C_OFF" "$*"
    STEP_NO=$((STEP_NO + 1))
    gui_send "$(( STEP_NO * 100 / (STEP_TOTAL + 1) ))"
    gui_send "# Step $STEP_NO of $STEP_TOTAL  -  $*"
}
ok()   { printf '%s  ok%s  %s\n' "$C_GREEN" "$C_OFF" "$*"; }
warn() { printf '%s  !!%s  %s\n' "$C_YELLOW" "$C_OFF" "$*"; }
info() { printf '      %s\n' "$*"; }
die()  {
    printf '\n%sError:%s %s\n' "$C_RED" "$C_OFF" "$*" >&2
    [ -f "$LOG" ] && printf 'Full log: %s\n' "$LOG" >&2
    if [ "$GUI" -eq 1 ]; then
        gui_progress_close
        local body
        body="$(gui_esc "$*")"
        [ -f "$LOG" ] && body="$body

<span foreground=\"$MUTED\">Full log: $(gui_esc "$LOG")</span>"
        body="$body

Need help? Give <b>AI-HELP.txt</b> and this message to an AI assistant."
        zen_box error "<span foreground=\"$ACCENT\">Setup stopped</span>" "$body"
    fi
    exit 1
}

ask() {
    # ask QUESTION [DETAILS] -> 0 for yes. details only go to the window,
    # the terminal already shows them as info lines.
    [ "$ASSUME_YES" -eq 1 ] && return 0
    if [ "$GUI" -eq 1 ]; then
        local body=""
        [ -n "${2:-}" ] && body="$(gui_esc "$2")"
        zen_box question "$(gui_esc "$1")" "$body" --ok-label="Yes" --cancel-label="No"
        return $?
    fi
    [ -t 0 ] || return 1
    local reply
    read -r -p "  $1 [y/N] " reply
    [[ "$reply" =~ ^[YyJj] ]]
}

usage() {
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
}

cleanup() {
    local d
    for d in "${TMP_DIRS[@]}"; do
        [ -n "$d" ] && [ -d "$d" ] && rm -rf -- "$d"
    done
    # never leave drive Z: open when the script stops early
    if [ "$Z_OPEN" -eq 1 ] && [ "$SANDBOX" -eq 1 ]; then
        lock_prefix
    fi
}
trap cleanup EXIT
trap 'echo; die "Cancelled."' INT TERM HUP

# ---------- arguments ----------

while [ $# -gt 0 ]; do
    case "$1" in
        --exe)        [ $# -ge 2 ] || die "--exe needs a file"; EXE_ARG="$2"; shift 2 ;;
        --exe=*)      EXE_ARG="${1#*=}"; shift ;;
        --game-dir)   [ $# -ge 2 ] || die "--game-dir needs a folder"; GAME_DIR_ARG="$2"; shift 2 ;;
        --game-dir=*) GAME_DIR_ARG="${1#*=}"; shift ;;
        --no-sandbox) SANDBOX=0; shift ;;
        --portable)   WINE_MODE="portable"; shift ;;
        --system-wine) WINE_MODE="system"; shift ;;
        --uninstall)  MODE="uninstall"; shift ;;
        -y|--yes)     ASSUME_YES=1; shift ;;
        --no-gui)     USE_GUI=0; shift ;;
        -h|--help)    usage ;;
        *)            die "Unknown option: $1 (try --help)" ;;
    esac
done

# root would build the prefix in /root and own the files
if [ "$(id -u)" -eq 0 ]; then
    die "Run this as your normal user, not with sudo. It asks for sudo itself when it needs it."
fi
[ -n "${HOME:-}" ] && [ -d "$HOME" ] || die "HOME is not set."
gui_init

# ---------- helpers ----------

# user_dir DESKTOP|DOWNLOAD FALLBACK -> localized folder, e.g. ~/Schreibtisch
user_dir() {
    local d="" cfg="${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs"
    if command -v xdg-user-dir >/dev/null 2>&1; then
        d="$(xdg-user-dir "$1" 2>/dev/null)"
    elif [ -f "$cfg" ]; then
        # lines look like: XDG_DESKTOP_DIR="$HOME/Schreibtisch"
        d="$(sed -nE "s/^XDG_${1}_DIR=\"(.*)\"$/\1/p" "$cfg" | head -1)"
        d="${d/#\$HOME/$HOME}"
    fi
    if [ -z "$d" ] || [ "$d" = "$HOME" ] || [ "${d#/}" = "$d" ]; then
        d="$HOME/$2"
    fi
    printf '%s' "$d"
}
desktop_dir()   { user_dir DESKTOP Desktop; }
downloads_dir() { user_dir DOWNLOAD Downloads; }

# a windows exe starts with "MZ"
is_pe() {
    [ -f "$1" ] && [ "$(head -c 2 -- "$1" 2>/dev/null)" = "MZ" ]
}

# wine helpers: quiet, logged, no menu entries from installers
WINEDLLOVERRIDES_BASE="winemenubuilder.exe=d"

pwine() {
    WINEPREFIX="$PREFIX" WINEARCH=win64 WINEDEBUG=-all \
    WINEDLLOVERRIDES="${EXTRA_OVERRIDES:+$EXTRA_OVERRIDES;}$WINEDLLOVERRIDES_BASE" \
        "$WINE_BIN" "$@" >>"$LOG" 2>&1
}

WINESERVER_BIN=""
find_wineserver() {
    local c
    for c in "$(command -v wineserver 2>/dev/null)" /usr/lib/wine/wineserver64 /usr/lib/wine/wineserver \
             /usr/lib64/wine/wineserver /opt/wine-stable/bin/wineserver /opt/wine-staging/bin/wineserver; do
        if [ -n "$c" ] && [ -x "$c" ]; then
            WINESERVER_BIN="$c"; return 0
        fi
    done
    return 1
}

pwineserver() {
    WINEPREFIX="$PREFIX" "${WINESERVER_BIN:-wineserver}" "$@" >>"$LOG" 2>&1
}

pwinetricks() {
    # capped so a stuck background process can't hang the setup forever
    # W_CACHE keeps its downloads in our folder, so uninstall removes them too
    WINEPREFIX="$PREFIX" WINEARCH=win64 WINEDEBUG=-all WINEDLLOVERRIDES="$WINEDLLOVERRIDES_BASE" \
        WINE="$WINE_BIN" WINESERVER="$WINESERVER_BIN" W_CACHE="$CACHE_DIR/winetricks" \
        timeout 2700 bash "$WINETRICKS_BIN" --unattended "$@" >>"$LOG" 2>&1
}

# wait for wine to finish, but not forever
wine_settle() {
    WINEPREFIX="$PREFIX" timeout 300 "${WINESERVER_BIN:-wineserver}" -w >>"$LOG" 2>&1
    pwineserver -k
    return 0
}

# fetch_verified URL FILE SHA256 -> downloads once, keeps it only if the hash matches
fetch_verified() {
    local url="$1" out="$2" sum="$3" tmp got
    if [ -f "$out" ] && [ "$(sha256sum -- "$out" | cut -d' ' -f1)" = "$sum" ]; then
        return 0
    fi
    rm -f -- "$out"
    new_tmp; tmp="$NEW_TMP"
    curl --fail --location --proto '=https' --proto-redir '=https' --tlsv1.2 --retry 3 \
        --progress-bar -o "$tmp/file" "$url" || return 1
    got="$(sha256sum -- "$tmp/file" | cut -d' ' -f1)"
    echo "download $url sha256 $got" >>"$LOG"
    if [ "$got" != "$sum" ]; then
        rm -f -- "$tmp/file"
        die "Download check failed for $(basename -- "$out"): wrong SHA-256. Stopped for safety."
    fi
    mv -f -- "$tmp/file" "$out"
}

reg_add() {
    # reg_add KEY NAME VALUE
    pwine reg add "$1" /v "$2" /t REG_SZ /d "$3" /f
}

# for fixes the launcher can't work without
reg_must() {
    reg_add "$@" || die "Could not write the registry value $1\\$2. Run the script again."
}

# only C: (the prefix) and G: (the game) stay visible to windows programs
lock_prefix() {
    local link base
    [ -d "$PREFIX/dosdevices" ] || return 0
    for link in "$PREFIX"/dosdevices/*; do
        base="${link##*/}"
        case "$base" in
            c:|g:|*::) ;;
            *) [ -L "$link" ] && rm -f -- "$link" ;;
        esac
    done
    # windows folders like Documents, Desktop or Templates link into the real home
    [ -d "$PREFIX/drive_c/users" ] || return 0
    while IFS= read -r -d '' link; do
        case "$(readlink -f -- "$link")" in
            "$PREFIX"/*) ;;
            *) rm -f -- "$link" && mkdir -p -- "$link" ;;
        esac
    done < <(find "$PREFIX/drive_c/users" -type l -print0 2>/dev/null)
    Z_OPEN=0
}

done_step() { [ -f "$STATE_DIR/$1" ]; }
mark_step() { : > "$STATE_DIR/$1"; }

# new_tmp -> sets NEW_TMP. kept inside our own folder, so nothing is left in /tmp
# (don't call it as $(new_tmp): the subshell would lose the cleanup list)
NEW_TMP=""
new_tmp() {
    mkdir -p -- "$CACHE_DIR/tmp" || die "Could not create a temp folder"
    NEW_TMP="$(mktemp -d "$CACHE_DIR/tmp/run.XXXXXXXX")" || die "Could not create a temp folder"
    TMP_DIRS+=("$NEW_TMP")
}

# ---------- uninstall ----------

if [ "$MODE" = "uninstall" ]; then
    step "Removing the $APP_NAME Linux setup"

    UNNOTICE="This deletes everything the Propnight Revival installer made:
 - the Wine setup with the launcher and its saved login
 - the portable Wine, winetricks and all downloads (.NET, WebView2, ...)
 - start/stop scripts, the log file and all shortcuts

It does NOT touch Steam, your Propnight game files or anything else.
Only files the installer created are removed."
    printf '\n%s\n\n' "$UNNOTICE"
    if [ ! -d "$INSTALL_DIR" ] && [ ! -f "$APPS_DIR/$APP_ID.desktop" ] && [ ! -f "$(desktop_dir)/$APP_ID.desktop" ]; then
        echo "  Nothing to remove, the installer's files are not there."
        [ "$GUI" -eq 1 ] && zen_box info "Nothing to remove" "The Propnight Revival installer's files are not on this computer."
        exit 0
    fi
    if [ "$GUI" -eq 1 ] && [ "$ASSUME_YES" -eq 0 ]; then
        zen_box question "<span foreground=\"$ACCENT\">Uninstall</span> - remove everything?" "$(gui_esc "$UNNOTICE")" \
            --ok-label="Remove everything" --cancel-label="Cancel"
        confirm=$?
    else
        ask "Remove everything now?"
        confirm=$?
    fi
    if [ "$confirm" -ne 0 ]; then
        if [ "$GUI" -eq 0 ] && [ ! -t 0 ] && [ "$ASSUME_YES" -eq 0 ]; then
            die "No terminal to ask in. Run it in a terminal, or add --yes."
        fi
        echo "  Nothing was removed."
        exit 0
    fi

    # guard against deleting anything else by mistake:
    # right name, a real folder (not a link to somewhere else), and our marker inside
    case "$INSTALL_DIR" in
        */propnight-revival-linux) ;;
        *) die "Unexpected install path: $INSTALL_DIR" ;;
    esac
    if [ -e "$INSTALL_DIR" ]; then
        [ -L "$INSTALL_DIR" ] && die "$INSTALL_DIR is a link, not the installer's folder. Nothing was removed."
        [ -f "$INSTALL_DIR/$MARKER" ] || die "$INSTALL_DIR was not made by this installer (marker file missing). Nothing was removed, to be safe."
    fi

    if [ -x "$PORTABLE_DIR/bin/wineserver" ]; then
        WINESERVER_BIN="$PORTABLE_DIR/bin/wineserver"
    fi
    if [ -d "$PREFIX" ] && { [ -n "$WINESERVER_BIN" ] || find_wineserver; }; then
        WINEPREFIX="$PREFIX" "$WINESERVER_BIN" -k >/dev/null 2>&1
        WINEPREFIX="$PREFIX" timeout 30 "$WINESERVER_BIN" -w >/dev/null 2>&1
    fi
    for f in "$APPS_DIR/$APP_ID.desktop" "$APPS_DIR/$APP_ID-stop.desktop"; do
        if [ -f "$f" ] && grep -q "propnight-revival-linux" "$f"; then
            rm -f -- "$f"
        fi
    done
    desk_file="$(desktop_dir)/$APP_ID.desktop"
    # only remove the desktop shortcut if it's ours
    if [ -f "$desk_file" ] && grep -q "propnight-revival-linux" "$desk_file"; then
        rm -f -- "$desk_file"
    fi
    if [ -d "$INSTALL_DIR" ] && [ -f "$INSTALL_DIR/$MARKER" ]; then
        rm -rf -- "$INSTALL_DIR"
    fi
    command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS_DIR" >/dev/null 2>&1
    ok "Everything the installer made is removed."
    echo
    info "Only these are left, on purpose:"
    info " - packages you agreed to install (e.g. wine, icoutils): remove them with your"
    info "   package manager if you want"
    info " - a Non-Steam Game entry, if you added one to Steam yourself: remove it in Steam"
    info " - the Revival files the launcher put into your Propnight folder. To get the"
    info "   original game back: Steam > Propnight > Properties > Installed Files >"
    info "   Verify integrity of game files"
    if [ "$GUI" -eq 1 ]; then
        zen_box info "<span foreground=\"#3FB950\">&#x2714;</span>  Everything the installer made is removed" "<b>Left on purpose:</b>
 &#x2022;  packages you agreed to install (e.g. wine) - remove them in your software manager if you want
 &#x2022;  a Non-Steam Game entry you added to Steam yourself - remove it in Steam
 &#x2022;  the Revival files the launcher put into your Propnight folder

<b>Original game files back:</b>
Steam  &#x2192;  Propnight  &#x2192;  Properties  &#x2192;  Installed Files  &#x2192;  <i>Verify integrity of game files</i>"
    fi
    exit 0
fi

# ---------- start ----------

printf '%s%s - Linux setup%s\n' "$C_BLUE" "$APP_NAME" "$C_OFF"
info "Unofficial community helper."
info "Everything is stored in: $INSTALL_DIR"
info "Log file: $LOG"

# ---------- consent ----------

NOTICE_TEXT=$(cat <<'NOTICE'
PROPNIGHT REVIVAL - LINUX / STEAMOS HELPER
Fan-made - test phase - no guaranteed functionality

This helper sets up everything the Propnight Revival launcher needs:
  1. checks your system and picks a Wine (yours, or a portable one)
  2. finds PropnightRevival.exe and your Steam copy of Propnight
  3. downloads winetricks and, if needed, the portable Wine
  4. builds a separate Wine environment just for the launcher
  5. installs .NET Framework 4.8 (the longest step, 5-15 minutes)
  6. installs DXVK/VKD3D (fast graphics) and Microsoft WebView2
  7. applies the fixes for the launcher and the Revival mods
  8. locks it down so Windows programs only see the game folder
  9. creates a desktop shortcut and a "Force close" entry
It takes 10 to 30 minutes. Small windows may pop up, don't close them.

  Before you continue, please note:
   - This is an unofficial community script, provided "as is", without any
     warranty. You use it at your own risk.
   - It downloads: winetricks and, if needed, a portable Wine from GitHub
     (both checked against fixed SHA-256 sums), Microsoft .NET Framework 4.8
     and the Microsoft Edge WebView2 Runtime from Microsoft, and DXVK/VKD3D
     from GitHub. By continuing you accept their licenses.
   - On normal Linux it may offer to install packages with sudo. It always
     shows the command and asks first. On SteamOS it never uses sudo.
   - The Propnight Revival launcher and its mods are third-party software.
     Whether you may use them with your copy of Propnight is your own decision.
   - It collects and sends no personal data.
   - This is a fan-made test version. It is not guaranteed to work on
     every system.
NOTICE
)
printf '\n%s\n\n' "$NOTICE_TEXT"
if [ "$GUI" -eq 1 ] && [ "$ASSUME_YES" -eq 0 ]; then
    G="<span foreground=\"$ACCENT\">&#x25CF;</span>"
    if ! zen_box question "Welcome! This sets up the Propnight Revival launcher." \
"$G  <b>1</b>  Check your system and pick a Wine (yours or a portable one)
$G  <b>2</b>  Find PropnightRevival.exe and your Steam copy of Propnight
$G  <b>3</b>  Download winetricks (and the portable Wine if needed)
$G  <b>4</b>  Build a separate Wine environment just for the launcher
$G  <b>5</b>  Install .NET Framework 4.8  <span foreground=\"$MUTED\">(longest step, 5-15 min)</span>
$G  <b>6</b>  Install DXVK/VKD3D and Microsoft WebView2
$G  <b>7</b>  Apply the fixes for the launcher and the Revival mods
$G  <b>8</b>  Lock it down: Windows programs only see the game folder
$G  <b>9</b>  Create a desktop shortcut and a <i>Force close</i> entry

<b>Time:</b> about 10-30 minutes.  Small windows may pop up - don't close them.
<b>Needed:</b> Propnight installed in Steam, PropnightRevival.exe from the official Revival source.

<span foreground=\"$MUTED\">Next you'll see a short notice (warranty, downloads, privacy).</span>" \
        --ok-label="Next" --cancel-label="Cancel"; then
        consent=1
    elif printf 'PLEASE READ BEFORE YOU INSTALL\n%s\n' "${NOTICE_TEXT#*Before you continue, please note:}" | zen --text-info --height=420 \
        --checkbox="I have read this and want to continue" --ok-label="Install" --cancel-label="Cancel"; then
        consent=0
    else
        consent=1
    fi
    unset G
else
    ask "Do you understand and want to continue?"
    consent=$?
fi
if [ "$consent" -ne 0 ]; then
    if [ "$GUI" -eq 0 ] && [ ! -t 0 ] && [ "$ASSUME_YES" -eq 0 ]; then
        die "No terminal to ask in. Run it in a terminal, or add --yes if you've read the notice."
    fi
    echo "  Nothing was changed. Bye!"
    exit 0
fi

mkdir -p -- "$INSTALL_DIR" "$CACHE_DIR" "$STATE_DIR" "$APPS_DIR" || die "Could not create $INSTALL_DIR"
# also tighten a folder left from an older run
chmod 700 "$INSTALL_DIR"
# marks the folder as ours, uninstall refuses to delete it without this
[ -f "$INSTALL_DIR/$MARKER" ] || printf 'Made by install-propnight-revival.sh. Uninstall removes this whole folder.\n' > "$INSTALL_DIR/$MARKER"
gui_progress_open
{
    echo "===== $(date) ====="
    uname -srm
    [ -f /etc/os-release ] && grep -E '^(PRETTY_NAME|VERSION_ID)=' /etc/os-release
} >>"$LOG" 2>&1

# a running launcher or game would be killed by the setup, so stop here instead
if pgrep -f '\\PropnightRevival\.exe$' >/dev/null 2>&1 || pgrep -f 'Win64.Propnight\.exe' >/dev/null 2>&1; then
    die "The Propnight Revival launcher or the game is still running. Close it first (or use \"Propnight Revival - Force close\"), then start this again."
fi

# ---------- 1. tools ----------

step "Checking required programs"

os_field() {
    # os_field ID -> value from /etc/os-release, without sourcing it
    [ -f /etc/os-release ] || return 0
    sed -n "s/^$1=//p" /etc/os-release | head -1 | tr -d '"' | tr '[:upper:]' '[:lower:]'
}

OS_ID="$(os_field ID)"
OS_LIKE="$(os_field ID_LIKE)"
OS_VARIANT="$(os_field VARIANT_ID)"

detect_pm() {
    case " $OS_ID $OS_LIKE " in
        *" opensuse"*|*" suse "*|*" sles "*)                          echo zypper; return ;;
        *" arch "*|*" manjaro "*|*" cachyos "*|*" endeavouros "*)     echo pacman; return ;;
        *" fedora "*|*" rhel "*|*" nobara "*)                         echo dnf; return ;;
        *" debian "*|*" ubuntu "*|*" linuxmint "*|*" pop "*)          echo apt; return ;;
    esac
    local pm
    for pm in zypper pacman dnf apt-get; do
        if command -v "$pm" >/dev/null 2>&1; then
            [ "$pm" = "apt-get" ] && pm=apt
            echo "$pm"; return
        fi
    done
    echo unknown
}

PM="$(detect_pm)"

# read-only systems (steam deck, atomic fedora) can't install packages normally
readonly_os=0
case " $OS_ID $OS_VARIANT " in
    *" steamos "*|*" bazzite "*|*" silverblue "*|*" kinoite "*|*" sericea "*|*" onyx "*|*" cosmic-atomic "*|*" aurora "*|*" bluefin "*)
        readonly_os=1 ;;
esac
[ -e /run/ostree-booted ] && readonly_os=1
case "$readonly_os" in
    1)
        info "Read-only system detected ($OS_ID). Nothing will be installed into the system,"
        info "everything stays in your home folder."
        PM="unknown" ;;
esac
echo "package manager: $PM" >>"$LOG"

# package name for each tool per package manager
pkg_for() {
    local tool="$1"
    case "$tool" in
        vulkan-intel)
            case "$PM" in zypper) echo libvulkan_intel ;; pacman) echo vulkan-intel ;; *) echo mesa-vulkan-drivers ;; esac ;;
        vulkan-amd)
            case "$PM" in zypper) echo libvulkan_radeon ;; pacman) echo vulkan-radeon ;; *) echo mesa-vulkan-drivers ;; esac ;;
        wrestool|icotool) echo icoutils ;;
        vulkaninfo) echo vulkan-tools ;;
        *) echo "$tool" ;;
    esac
}

install_pkgs() {
    # install_pkgs pkg... -> asks first, uses sudo, never runs anything else
    local pkgs=("$@") cmd=()
    case "$PM" in
        zypper) cmd=(sudo zypper --non-interactive install) ;;
        pacman) cmd=(sudo pacman -S --needed --noconfirm) ;;
        dnf)    cmd=(sudo dnf install -y) ;;
        apt)    cmd=(sudo apt-get install -y) ;;
        *)      return 1 ;;
    esac
    echo
    info "This will run:  ${cmd[*]} ${pkgs[*]}"
    ask "Install now?" "These packages are needed or recommended:
  ${pkgs[*]}

This will run (asks for your password):
  ${cmd[*]} ${pkgs[*]}" || return 1
    # packages must be readable by everyone, not just us
    (
        umask 022
        if [ "$PM" = "apt" ]; then
            sudo apt-get update || exit 1
        fi
        "${cmd[@]}" "${pkgs[@]}"
    )
}

# basic tools every supported system has; nothing to install here
for tool in curl tar xz sha256sum timeout find pgrep; do
    command -v "$tool" >/dev/null 2>&1 || die "'$tool' is missing. Please install it with your package manager."
done

# which wine: the distro one if it's new enough, otherwise the portable one
sys_wine_major() {
    local v
    v="$(wine --version 2>/dev/null | grep -oE '[0-9]+' | head -1)"
    [[ "$v" =~ ^[0-9]+$ ]] && echo "$v" || echo 0
}

if [ -z "$WINE_MODE" ]; then
    if [ "$readonly_os" -eq 1 ]; then
        WINE_MODE="portable"
    elif command -v wine >/dev/null 2>&1 && [ "$(sys_wine_major)" -ge 10 ]; then
        WINE_MODE="system"
    else
        WINE_MODE="portable"
    fi
fi
echo "wine mode: $WINE_MODE" >>"$LOG"

if [ "$WINE_MODE" = "system" ]; then
    if ! command -v wine >/dev/null 2>&1; then
        warn "Wine is not installed."
        [ "$PM" = "pacman" ] && info "Arch: if pacman can't find wine, enable the [multilib] repo in /etc/pacman.conf."
        if [ "$PM" = "unknown" ] || ! install_pkgs wine; then
            die "Install wine with your package manager, or run again with --portable (no admin rights needed)."
        fi
    fi
    WINE_BIN="$(command -v wine)"
    find_wineserver || die "wineserver was not found. Your wine package looks incomplete. Try --portable."
    if [ "$(sys_wine_major)" -lt 10 ]; then
        warn "Your wine is version $(wine --version 2>/dev/null). The launcher needs wine 10 or newer."
        info "Run the script again with --portable to use a tested portable Wine instead."
        ask "Continue with the old wine anyway?" "Your Wine is older than version 10. The launcher may not work with it.
Better: answer No and start the installer again without --system-wine." || exit 1
    fi
    ok "Using your system Wine: $(wine --version 2>/dev/null)"
else
    ok "Using a portable Wine $WINE_PORTABLE_NAME (stays inside $INSTALL_DIR, no admin rights needed)"
fi

# optional extras, only where packages can be installed
optional=()
if [ "$PM" != "unknown" ]; then
    { command -v wrestool >/dev/null 2>&1 && command -v icotool >/dev/null 2>&1; } || optional+=(icoutils)
    command -v vulkaninfo >/dev/null 2>&1 || optional+=(vulkan-tools)
    if [ ${#optional[@]} -gt 0 ]; then
        info "Optional extras not installed: ${optional[*]} (real launcher icon, GPU check)"
        install_pkgs "${optional[@]}" || info "Skipped, setup continues without them."
    fi
fi

# vulkan: DXVK needs a real GPU driver
gpu_vendors=""
for f in /sys/class/drm/card*/device/vendor; do
    [ -r "$f" ] && gpu_vendors="$gpu_vendors $(cat "$f")"
done
if command -v vulkaninfo >/dev/null 2>&1; then
    if vulkaninfo --summary 2>/dev/null | grep -qE 'PHYSICAL_DEVICE_TYPE_(INTEGRATED|DISCRETE)_GPU'; then
        ok "Vulkan GPU driver found"
    else
        warn "No Vulkan GPU driver found. The game would be extremely slow."
        vk_pkgs=()
        [[ "$gpu_vendors" == *0x8086* ]] && vk_pkgs+=("$(pkg_for vulkan-intel)")
        [[ "$gpu_vendors" == *0x1002* ]] && vk_pkgs+=("$(pkg_for vulkan-amd)")
        if [[ "$gpu_vendors" == *0x10de* ]]; then
            info "NVIDIA GPU: install the proprietary NVIDIA driver the way your distro recommends."
        fi
        if [ ${#vk_pkgs[@]} -gt 0 ] && [ "$PM" != "unknown" ]; then
            mapfile -t vk_pkgs < <(printf '%s\n' "${vk_pkgs[@]}" | awk '!seen[$0]++')
            install_pkgs "${vk_pkgs[@]}" || info "Skipped. Install the Vulkan driver for your GPU later."
        fi
    fi
else
    # no vulkaninfo: look for the mesa driver files instead
    vk_pkgs=()
    if [[ "$gpu_vendors" == *0x8086* ]] && ! compgen -G "/usr/share/vulkan/icd.d/intel*_icd*.json" >/dev/null; then
        vk_pkgs+=("$(pkg_for vulkan-intel)")
    fi
    if [[ "$gpu_vendors" == *0x1002* ]] && ! compgen -G "/usr/share/vulkan/icd.d/radeon_icd*.json" >/dev/null; then
        vk_pkgs+=("$(pkg_for vulkan-amd)")
    fi
    if [ ${#vk_pkgs[@]} -gt 0 ] && [ "$PM" != "unknown" ]; then
        warn "The Vulkan driver for your GPU seems to be missing."
        mapfile -t vk_pkgs < <(printf '%s\n' "${vk_pkgs[@]}" | awk '!seen[$0]++')
        install_pkgs "${vk_pkgs[@]}" || info "Skipped. Install the Vulkan driver for your GPU later."
    else
        info "vulkaninfo is not installed, skipped the detailed GPU check."
    fi
fi

# ---------- 2. launcher exe ----------

step "Looking for PropnightRevival.exe"

EXE=""
if [ -n "$EXE_ARG" ]; then
    EXE_ARG="${EXE_ARG/#\~/$HOME}"
    [ -f "$EXE_ARG" ] || die "File not found: $EXE_ARG"
    EXE="$(readlink -f -- "$EXE_ARG")"
elif [ -f "$LAUNCHER_EXE" ]; then
    EXE="$LAUNCHER_EXE"
    info "Using the launcher that is already installed."
else
    mapfile -t found < <(
        for d in "$(downloads_dir)" "$(desktop_dir)" "$HOME" "$PWD"; do
            [ -d "$d" ] && find "$d" -maxdepth 3 -type f -iname 'PropnightRevival*.exe' \
                -not -path '*/propnight-revival-linux/*' -printf '%T@\t%p\n' 2>/dev/null
        done | sort -rn | cut -f2- | awk '!seen[$0]++'
    )
    if [ ${#found[@]} -eq 1 ]; then
        EXE="${found[0]}"
    elif [ ${#found[@]} -gt 1 ]; then
        info "Found more than one (newest first):"
        i=1
        for f in "${found[@]}"; do info "  $i) $f"; i=$((i+1)); done
        if [ "$ASSUME_YES" -eq 1 ]; then
            EXE="${found[0]}"
        elif [ "$GUI" -eq 1 ]; then
            list=(); first=TRUE
            for f in "${found[@]}"; do list+=("$first" "$f"); first=FALSE; done
            EXE="$(zen --list --radiolist --height=320 --text="More than one PropnightRevival.exe was found (newest first). Which one should be used?" \
                --column="" --column="File" "${list[@]}")" || die "Cancelled."
            [ -n "$EXE" ] || EXE="${found[0]}"
        elif [ ! -t 0 ]; then
            EXE="${found[0]}"
        else
            read -r -p "  Which one? [1] " pick
            pick="${pick:-1}"
            if [[ "$pick" =~ ^[0-9]+$ ]] && [ "$pick" -ge 1 ] && [ "$pick" -le ${#found[@]} ]; then
                EXE="${found[$((pick-1))]}"
            else
                die "Invalid choice."
            fi
        fi
    fi
fi

if [ -z "$EXE" ] && [ "$GUI" -eq 1 ]; then
    zen --info --no-wrap --text="PropnightRevival.exe was not found in Downloads, on the Desktop or in your home folder.

Please select it in the next window.
(Download it only from the official Propnight Revival website or Discord.)"
    EXE="$(zen --file-selection --title="Select PropnightRevival.exe" --file-filter="Windows program (*.exe) | *.exe *.EXE")" \
        || die "No file selected. Run the installer again when you have PropnightRevival.exe."
    [ -f "$EXE" ] && EXE="$(readlink -f -- "$EXE")"
fi
if [ -z "$EXE" ]; then
    [ -t 0 ] || die "PropnightRevival.exe not found. Run again with --exe /path/to/PropnightRevival.exe"
    info "Not found in Downloads, Desktop or your home folder."
    read -r -p "  Drag PropnightRevival.exe into this window (or type its path), then press Enter: " typed
    # file managers add quotes or a trailing space when dragging
    typed="${typed%"${typed##*[![:space:]]}"}"
    typed="${typed#\'}"; typed="${typed%\'}"; typed="${typed#\"}"; typed="${typed%\"}"
    typed="${typed#file://}"
    typed="${typed//%20/ }"
    typed="${typed/#\~/$HOME}"
    [ -f "$typed" ] || die "File not found: $typed"
    EXE="$(readlink -f -- "$typed")"
fi

is_pe "$EXE" || die "$EXE is not a Windows program. Download the launcher again from the official Propnight Revival source."
EXE_SHA="$(sha256sum -- "$EXE" | cut -d' ' -f1)"
ok "Launcher: $EXE"
info "SHA-256: $EXE_SHA"
info "Only use a launcher downloaded from the official Propnight Revival website or Discord."
echo "launcher: $EXE sha256 $EXE_SHA" >>"$LOG"

# ---------- 3. steam game folder ----------

step "Looking for your Steam copy of Propnight"

GAME_DIR=""
if [ -n "$GAME_DIR_ARG" ]; then
    GAME_DIR_ARG="${GAME_DIR_ARG/#\~/$HOME}"
    [ -d "$GAME_DIR_ARG" ] || die "Folder not found: $GAME_DIR_ARG"
    GAME_DIR="$(readlink -f -- "$GAME_DIR_ARG")"
    # it becomes drive G:, so it must really be the game and nothing bigger
    [ -d "$GAME_DIR/Propnight/Binaries/Win64" ] \
        || die "$GAME_DIR is not a Propnight folder (Propnight/Binaries/Win64 is missing inside it)."
else
    steam_roots=(
        "$HOME/.local/share/Steam"
        "$HOME/.steam/steam"
        "$HOME/.steam/root"
        "$HOME/.steam/debian-installation"
        "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"
        "$HOME/.var/app/com.valvesoftware.Steam/data/Steam"
        "$HOME/snap/steam/common/.local/share/Steam"
    )
    libraries=()
    for root in "${steam_roots[@]}"; do
        [ -d "$root/steamapps" ] || continue
        libraries+=("$(readlink -f -- "$root")")
        for vdf in "$root/steamapps/libraryfolders.vdf" "$root/config/libraryfolders.vdf"; do
            [ -f "$vdf" ] || continue
            # every extra library is a line like:  "path"  "/mnt/games/SteamLibrary"
            while IFS= read -r p; do
                [ -n "$p" ] && [ -d "$p/steamapps" ] && libraries+=("$(readlink -f -- "$p")")
            done < <(sed -nE 's/^[[:space:]]*"path"[[:space:]]+"(.*)"[[:space:]]*$/\1/p' "$vdf" | sed 's/\\\\/\\/g')
        done
    done
    if [ ${#libraries[@]} -gt 0 ]; then
        mapfile -t libraries < <(printf '%s\n' "${libraries[@]}" | awk 'NF && !seen[$0]++')
    fi
    echo "steam libraries: ${libraries[*]:-none}" >>"$LOG"

    for lib in "${libraries[@]}"; do
        manifest="$lib/steamapps/appmanifest_$STEAM_APP_ID.acf"
        name="Propnight"
        if [ -f "$manifest" ]; then
            n="$(sed -nE 's/^[[:space:]]*"installdir"[[:space:]]+"(.*)"[[:space:]]*$/\1/p' "$manifest" | head -1)"
            # a folder name, never a path
            [[ -n "$n" && "$n" != */* && "$n" != *..* ]] && name="$n"
        fi
        if [ -d "$lib/steamapps/common/$name" ]; then
            GAME_DIR="$lib/steamapps/common/$name"
            break
        fi
    done
fi

if [ -n "$GAME_DIR" ]; then
    if [ -d "$GAME_DIR/Propnight/Binaries/Win64" ]; then
        ok "Game folder: $GAME_DIR"
    else
        warn "Found $GAME_DIR but it does not look like a complete Propnight install."
        info "Check it in Steam (Verify integrity), then run this script again."
    fi
else
    warn "Propnight was not found in any Steam library."
    info "Install it in Steam, then run this script again (it repairs/updates the setup)."
    info "Or point to it yourself:  $0 --game-dir /path/to/steamapps/common/Propnight"
fi
echo "game dir: ${GAME_DIR:-not found}" >>"$LOG"

# ---------- 3b. wine + winetricks ----------

step "Getting Wine and winetricks"
mkdir -p -- "$TOOLS_DIR"

# leftovers of the wine test script, all inside our own folder
rm -rf -- "$INSTALL_DIR/wine-test"
rm -f -- "$INSTALL_DIR/start-wine-test.sh" "$INSTALL_DIR/start.sh.before-wine-test" "$INSTALL_DIR/stop.sh.before-wine-test"

PREFIX_UPDATE=0
if [ "$WINE_MODE" = "portable" ]; then
    # an older portable wine gets replaced, the prefix is updated later
    if [ -x "$PORTABLE_DIR/bin/wine" ] && [ "$(cat "$STATE_DIR/portable-wine" 2>/dev/null)" != "$WINE_PORTABLE_FILE" ]; then
        info "Updating the portable Wine to $WINE_PORTABLE_NAME..."
        WINEPREFIX="$PREFIX" "$PORTABLE_DIR/bin/wineserver" -k >>"$LOG" 2>&1
        rm -rf -- "$PORTABLE_DIR"
        PREFIX_UPDATE=1
    fi
    if [ ! -x "$PORTABLE_DIR/bin/wine" ] || [ ! -x "$PORTABLE_DIR/bin/wineserver" ]; then
        info "Downloading portable Wine $WINE_PORTABLE_NAME from GitHub (about 100 MB)..."
        fetch_verified "$WINE_PORTABLE_URL" "$CACHE_DIR/$WINE_PORTABLE_FILE" "$WINE_PORTABLE_SHA256" \
            || die "Portable Wine download failed. Check your internet connection and run again."
        new_tmp; tmp="$NEW_TMP"
        tar -xJf "$CACHE_DIR/$WINE_PORTABLE_FILE" -C "$tmp" || die "Could not unpack the portable Wine."
        unpacked="$(find "$tmp" -mindepth 1 -maxdepth 1 -type d | head -1)"
        [ -x "$unpacked/bin/wine" ] || die "The portable Wine archive looks wrong. Stopped."
        rm -rf -- "$PORTABLE_DIR"
        mv -- "$unpacked" "$PORTABLE_DIR" || die "Could not install the portable Wine."
        printf '%s\n' "$WINE_PORTABLE_FILE" > "$STATE_DIR/portable-wine"
    fi
    # only keep the current wine archive
    for f in "$CACHE_DIR"/wine-*-amd64-wow64.tar.xz; do
        [ -f "$f" ] && [ "${f##*/}" != "$WINE_PORTABLE_FILE" ] && rm -f -- "$f"
    done
    WINE_BIN="$PORTABLE_DIR/bin/wine"
    WINESERVER_BIN="$PORTABLE_DIR/bin/wineserver"
    [ -x "$WINE_BIN" ] && [ -x "$WINESERVER_BIN" ] || die "Portable Wine is incomplete. Run the script again."
    ok "Portable Wine ready (SHA-256 checked)"
fi

WINETRICKS_BIN="$TOOLS_DIR/winetricks"
fetch_verified "$WINETRICKS_URL" "$WINETRICKS_BIN" "$WINETRICKS_SHA256" \
    || die "winetricks download failed. Check your internet connection and run again."
ok "winetricks $WINETRICKS_VERSION ready (SHA-256 checked)"
echo "wine: $WINE_BIN / $WINESERVER_BIN" >>"$LOG"

# ---------- 4. wine prefix ----------

step "Preparing the wine environment (first run takes a while)"

# a prefix made by another wine (e.g. system wine 12 -> portable 11) isn't safe to reuse
if done_step prefix && [ -f "$STATE_DIR/wine-mode" ] && [ "$(cat "$STATE_DIR/wine-mode")" != "$WINE_MODE" ]; then
    warn "This setup was made with a different Wine ($(cat "$STATE_DIR/wine-mode") -> $WINE_MODE)."
    info "The Wine environment has to be rebuilt. The launcher's saved login is lost, you'll log in again."
    ask "Rebuild it now?" "This setup was made with a different Wine. The Wine environment has to be rebuilt.
The launcher's saved login is lost, you'll log in again." || die "Nothing changed. Run again without --portable/--system-wine to keep the old setup."
    pwineserver -k
    case "$PREFIX" in */propnight-revival-linux/prefix) rm -rf -- "$PREFIX" ;; *) die "Unexpected prefix path" ;; esac
    rm -f -- "$STATE_DIR"/prefix "$STATE_DIR"/dotnet48 "$STATE_DIR"/dxvk
fi

if ! done_step prefix; then
    # skip the mono/gecko popups, .NET replaces mono anyway
    EXTRA_OVERRIDES="mscoree=;mshtml=" pwine wineboot -u || die "Creating the wine prefix failed"
    wine_settle
    mark_step prefix
elif [ "$PREFIX_UPDATE" -eq 1 ]; then
    info "Updating the Wine environment for the new Wine..."
    EXTRA_OVERRIDES="mscoree=;mshtml=" pwine wineboot -u || die "Updating the wine prefix failed"
    wine_settle
fi
printf '%s\n' "$WINE_MODE" > "$STATE_DIR/wine-mode"

# installers need the full disk (Z:) for a moment, it is removed again at the end
if [ -d "$PREFIX/dosdevices" ]; then
    Z_OPEN=1
    ln -sfn / "$PREFIX/dosdevices/z:"
fi

# no desktop entries or file associations from windows installers
reg_must 'HKCU\Software\Wine\DllOverrides' winemenubuilder.exe ""
# show folders like .local in wine file dialogs
reg_add 'HKCU\Software\Wine' ShowDotFiles Y
ok "Wine prefix ready: $PREFIX"

# ---------- 5. .NET ----------

step "Installing .NET Framework 4.8 (5-15 minutes, windows may pop up, just wait)"
if ! done_step dotnet48; then
    pwinetricks -q dotnet48 || die ".NET 4.8 install failed."
    wine_settle
    mark_step dotnet48
fi
ok ".NET 4.8 installed"

# dotnet48 leaves the prefix on windows 7, webview2 needs 10
if ! pwinetricks -q win10; then
    reg_must 'HKCU\Software\Wine' Version win10
fi
pwineserver -k

# ---------- 6. DXVK / VKD3D ----------
# before webview2: its updater service can make winetricks wait forever

step "Installing DXVK and VKD3D (fast DirectX on Vulkan)"
if ! done_step dxvk; then
    dx_verbs=(dxvk)
    if command -v unzstd >/dev/null 2>&1 || command -v zstd >/dev/null 2>&1; then
        dx_verbs+=(vkd3d)
    else
        info "zstd is missing, skipping VKD3D (only needed for DirectX 12; use DirectX 11 in the game)."
    fi
    if pwinetricks -q "${dx_verbs[@]}"; then
        mark_step dxvk
    else
        warn "DXVK/VKD3D install failed. The game still runs, but slower. Rerun the script later to retry."
    fi
    wine_settle
fi
done_step dxvk && ok "DXVK and VKD3D installed"

# ---------- 7. WebView2 ----------

step "Installing the Microsoft Edge WebView2 Runtime"

webview_ok() {
    compgen -G "$PREFIX/drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application/*/msedgewebview2.exe" >/dev/null
}

if ! webview_ok; then
    installer="$CACHE_DIR/MicrosoftEdgeWebView2RuntimeInstallerX64.exe"
    if ! is_pe "$installer"; then
        rm -f -- "$installer"
        new_tmp; tmp="$NEW_TMP"
        info "Downloading from Microsoft (about 180 MB)..."
        # https only, no downgrade on redirects
        final_url="$(curl --fail --location --proto '=https' --proto-redir '=https' --tlsv1.2 \
            --retry 3 --progress-bar -o "$tmp/webview2.exe" -w '%{url_effective}' "$WEBVIEW2_URL")" \
            || die "WebView2 download failed. Check your internet connection."
        final_host="$(printf '%s' "$final_url" | sed -E 's#^https://([^/:]+).*#\1#')"
        echo "webview2 final url: $final_url" >>"$LOG"
        # the file must come from a microsoft server
        case "$final_host" in
            microsoft.com|*.microsoft.com|*.msedge.net|*.windowsupdate.com) ;;
            *) die "WebView2 download was redirected to an unexpected server ($final_host). Stopped for safety." ;;
        esac
        size="$(stat -c %s "$tmp/webview2.exe" 2>/dev/null || echo 0)"
        if ! is_pe "$tmp/webview2.exe" || [ "$size" -lt 50000000 ]; then
            die "The WebView2 download looks broken (size $size bytes). Run the script again."
        fi
        echo "webview2 sha256: $(sha256sum "$tmp/webview2.exe" | cut -d' ' -f1)" >>"$LOG"
        mv -f -- "$tmp/webview2.exe" "$installer"
    fi
    # the edge updater keeps running after install, so cap the wait
    WINEPREFIX="$PREFIX" WINEDEBUG=-all WINEDLLOVERRIDES="$WINEDLLOVERRIDES_BASE" \
        timeout 900 "$WINE_BIN" "$installer" /silent /install >>"$LOG" 2>&1
    sleep 3
    pwineserver -k
    webview_ok || die "WebView2 did not install. Run the script again; if it keeps failing, see the log."
fi
ok "WebView2 installed"

# ---------- 8. wine fixes ----------

step "Applying the wine fixes for the launcher and the revival mods"

# webview2 only draws its page under wine when it thinks it runs on windows 8
reg_must 'HKCU\Software\Wine\AppDefaults\msedgewebview2.exe' Version win8
# the revival mod loader ships its own copies of these dlls next to the game
for dll in dwmapi xinput1_3 msacm32; do
    reg_must 'HKCU\Software\Wine\AppDefaults\Propnight.exe\DllOverrides' "$dll" native,builtin
done
pwineserver -k
ok "WebView2 render fix and mod loader DLL overrides set"

# ---------- 9. launcher files ----------

step "Installing the launcher"
mkdir -p -- "$LAUNCHER_DIR" || die "Could not create $LAUNCHER_DIR"
if [ "$EXE" != "$LAUNCHER_EXE" ]; then
    cp -f -- "$EXE" "$LAUNCHER_EXE" || die "Could not copy the launcher."
    # some launcher builds ship their WebView2 dlls and config next to the exe.
    # only those exact names, never random files from e.g. the Downloads folder
    src_dir="$(dirname -- "$EXE")"
    for extra in "$src_dir"/Microsoft.Web.WebView2.*.dll "$src_dir"/WebView2Loader.dll \
                 "$src_dir"/PropnightRevival*.config "$src_dir"/PropnightRevival*.json; do
        [ -f "$extra" ] && cp -f -- "$extra" "$LAUNCHER_DIR/"
    done
fi
ok "Launcher copied to C:\\PropnightRevival inside the prefix"

# ---------- 10. lock the prefix down ----------

step "Locking down the wine prefix"

dosdev="$PREFIX/dosdevices"
if [ "$SANDBOX" -eq 1 ]; then
    lock_prefix
    ok "Windows programs can no longer see your home folder or the rest of the disk"
else
    Z_OPEN=0
    warn "--no-sandbox: wine keeps access to your whole disk (drive Z:)."
fi

# the game folder as its own drive, the only outside folder the launcher sees
if [ -n "$GAME_DIR" ]; then
    ln -sfn -- "$GAME_DIR" "$dosdev/$GAME_DRIVE"
    ok "Game folder available as drive G:"
fi

# ---------- 11. start / stop scripts ----------

step "Creating start and stop scripts"

# values are written into the scripts with printf %q so odd paths can't break them
{
    echo '#!/usr/bin/env bash'
    echo '# Starts the Propnight Revival launcher. Made by install-propnight-revival.sh'
    printf 'export WINEPREFIX=%q\n' "$PREFIX"
    if [ "$WINE_MODE" = "portable" ]; then
        echo '# the portable wine made by the installer'
        printf 'export WINE=%q\n' "$WINE_BIN"
        printf 'export WINESERVER=%q\n' "$WINESERVER_BIN"
    else
        echo '# use the wine in PATH, fall back to the one found at setup'
        # shellcheck disable=SC2016  # written literally into start.sh
        printf 'WINE="$(command -v wine 2>/dev/null)"; export WINE="${WINE:-%s}"\n' "$(printf '%q' "$WINE_BIN")"
        # shellcheck disable=SC2016
        printf 'WINESERVER="$(command -v wineserver 2>/dev/null)"; export WINESERVER="${WINESERVER:-%s}"\n' "$(printf '%q' "$WINESERVER_BIN")"
    fi
    echo 'export WINEARCH=win64'
    echo 'export WINEDEBUG=-all'
    echo 'export WINEDLLOVERRIDES="winemenubuilder.exe=d"'
    echo '# software drawing keeps the mouse cursor visible in the launcher (wine bug 58922)'
    echo 'export WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS="--disable-gpu"'
    echo '# small fps counter in the game, delete this line to hide it'
    echo 'export DXVK_HUD=fps'
    echo ''
    cat <<'HEAD'
# already open? then do nothing instead of killing it
if pgrep -f '\\PropnightRevival\.exe$' >/dev/null 2>&1; then
    command -v notify-send >/dev/null 2>&1 && \
        notify-send "Propnight Revival" "Already running. If it's stuck, use \"Propnight Revival - Force close\"."
    exit 0
fi

# close leftovers from the last run
"$WINESERVER" -k 2>/dev/null
sleep 1

HEAD
    printf 'cd %q || exit 1\n' "$LAUNCHER_DIR"
    if [ "$SANDBOX" -eq 1 ]; then
        cat <<'LOCK'

# wine updates can bring back drive Z: and the links into your home folder.
# remove them again: only C: (the prefix) and G: (the game) stay visible.
lockdown() {
    local l
    for l in "$WINEPREFIX"/dosdevices/*; do
        case "${l##*/}" in
            c:|g:|*::) ;;
            *) [ -L "$l" ] && rm -f -- "$l" ;;
        esac
    done
    while IFS= read -r -d '' l; do
        case "$(readlink -f -- "$l")" in
            "$WINEPREFIX"/*) ;;
            *) rm -f -- "$l" && mkdir -p -- "$l" ;;
        esac
    done < <(find "$WINEPREFIX/drive_c/users" -type l -print0 2>/dev/null)
}

lockdown
"$WINE" PropnightRevival.exe &
pid=$!
# a wine update rebuilds the prefix after start, so keep checking for a minute
for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
    sleep 5
    kill -0 "$pid" 2>/dev/null || break
    lockdown
done
wait "$pid"
LOCK
    else
        # shellcheck disable=SC2016  # written literally into start.sh
        echo 'exec "$WINE" PropnightRevival.exe'
    fi
} > "$INSTALL_DIR/start.sh"

{
    echo '#!/usr/bin/env bash'
    echo '# Force closes Propnight and the launcher. Made by install-propnight-revival.sh'
    echo '# note: this also closes Propnight if it was started from Steam'
    echo 'pkill -9 -f "Win64.Propnight.exe"'
    # shellcheck disable=SC2016  # written literally into stop.sh
    if [ "$WINE_MODE" = "portable" ]; then
        printf 'WS=%q\n' "$WINESERVER_BIN"
    else
        printf 'WS="$(command -v wineserver 2>/dev/null)"; WS="${WS:-%s}"\n' "$(printf '%q' "$WINESERVER_BIN")"
    fi
    # shellcheck disable=SC2016
    printf 'WINEPREFIX=%q "$WS" -k\n' "$PREFIX"
} > "$INSTALL_DIR/stop.sh"

chmod 700 "$INSTALL_DIR/start.sh" "$INSTALL_DIR/stop.sh"
if ! bash -n "$INSTALL_DIR/start.sh" || ! bash -n "$INSTALL_DIR/stop.sh"; then
    die "Generated scripts are broken, please report this."
fi
ok "start.sh and stop.sh created"

# ---------- 12. icon + shortcuts ----------

step "Creating menu and desktop shortcuts"

ICON="applications-games"
if command -v wrestool >/dev/null 2>&1 && command -v icotool >/dev/null 2>&1; then
    new_tmp; tmp="$NEW_TMP"
    if wrestool -x -t 14 -o "$tmp" "$LAUNCHER_EXE" >>"$LOG" 2>&1 \
        && compgen -G "$tmp/*.ico" >/dev/null \
        && icotool -x -o "$tmp" "$tmp"/*.ico >>"$LOG" 2>&1; then
        biggest="$(find "$tmp" -maxdepth 1 -name '*.png' -printf '%s\t%p\n' | sort -rn | head -1 | cut -f2-)"
        if [ -n "$biggest" ]; then
            cp -f -- "$biggest" "$INSTALL_DIR/icon.png"
            ICON="$INSTALL_DIR/icon.png"
        fi
    fi
fi
[ "$ICON" = "applications-games" ] && info "Using a standard game icon (icoutils not installed)."

# desktop entry values: escape what the spec treats as special
# shellcheck disable=SC2016  # literal backtick and dollar are wanted here
desk_escape() { printf '%s' "$1" | sed -e 's/\\/\\\\\\\\/g' -e 's/"/\\"/g' -e 's/`/\\`/g' -e 's/\$/\\$/g' -e 's/%/%%/g'; }

write_desktop() {
    # write_desktop FILE NAME COMMENT SCRIPT ICON
    {
        echo '[Desktop Entry]'
        echo 'Type=Application'
        echo "Name=$2"
        echo "Comment=$3"
        echo "Exec=\"$(desk_escape "$4")\""
        echo "Path=${INSTALL_DIR//\\/\\\\}"
        echo "Icon=$5"
        echo 'Terminal=false'
        echo 'Categories=Game;'
        echo 'StartupNotify=false'
        echo 'X-Created-By=propnight-revival-linux'
    } > "$1"
    chmod 700 "$1"
}

write_desktop "$APPS_DIR/$APP_ID.desktop" "$APP_NAME" "Propnight Revival launcher (wine)" "$INSTALL_DIR/start.sh" "$ICON"
write_desktop "$APPS_DIR/$APP_ID-stop.desktop" "$APP_NAME - Force close" "Close a stuck Propnight or launcher" "$INSTALL_DIR/stop.sh" "process-stop"

DESK="$(desktop_dir)"
if [ -d "$DESK" ]; then
    cp -f -- "$APPS_DIR/$APP_ID.desktop" "$DESK/$APP_ID.desktop"
    chmod 700 "$DESK/$APP_ID.desktop"
    # gnome only starts desktop files marked as trusted
    command -v gio >/dev/null 2>&1 && gio set "$DESK/$APP_ID.desktop" metadata::trusted true >/dev/null 2>&1
    ok "Desktop shortcut created"
else
    info "No desktop folder found, skipped the desktop shortcut."
fi
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS_DIR" >/dev/null 2>&1
ok "Menu entries: \"$APP_NAME\" and \"$APP_NAME - Force close\""

# ---------- done ----------

gui_progress_close
printf '\n%sAll done!%s\n\n' "$C_GREEN" "$C_OFF"
echo "1. Start \"$APP_NAME\" from your desktop or app menu."
if [ -n "$GAME_DIR" ]; then
    echo "2. If the launcher asks for the Propnight folder, choose drive  G:\\  and click \"Use this folder\"."
    echo "   (Or type  G:\\  into the \"File name\" field.)"
else
    echo "2. Install Propnight in Steam, then run this script again so the launcher can find it."
fi
echo "3. Press Play in the launcher."
echo
echo "Game stuck or won't close?  App menu > \"$APP_NAME - Force close\""
echo "Repair or update the setup: run this script again."
echo "Remove everything:          $0 --uninstall"
if [ "$OS_ID" = "steamos" ]; then
    echo
    echo "Steam Deck Gaming Mode (optional):"
    echo "  In Desktop Mode open Steam > Games > Add a Non-Steam Game > Browse,"
    echo "  set the file type to \"All Files\" and pick:"
    echo "    $INSTALL_DIR/start.sh"
    echo "  Don't turn on a Proton/compatibility tool for it."
fi

if [ "$GUI" -eq 1 ]; then
    C="<span foreground=\"$ACCENT\"><b>"; E="</b></span>"
    if [ -n "$GAME_DIR" ]; then
        folder_line="${C}2${E}  If the launcher asks for the Propnight folder: type  <b>G:\\\\</b>  and click <i>Use this folder</i>"
    else
        folder_line="${C}2${E}  Propnight was not found: install it in Steam, then run this installer again"
    fi
    done_body="<b>How to play:</b>
${C}1${E}  Start <b>$APP_NAME</b> from your desktop or app menu
$folder_line
${C}3${E}  Log in and press <b>Play</b> in the launcher

<b>Always start the game from the launcher</b>, not from Steam.
Game stuck?  App menu  &#x2192;  <i>$APP_NAME - Force close</i>
Remove everything again?  Double-click <i>Uninstall Propnight Revival</i>

<span foreground=\"$MUTED\">Fan-made test version - no guaranteed functionality.
Problems? Give AI-HELP.txt to an AI assistant.</span>"
    if [ "$OS_ID" = "steamos" ]; then
        done_body="$done_body

<b>Steam Deck Gaming Mode</b> (optional): see the SteamOS guide, step 8."
    fi
    zen_box info "<span foreground=\"#3FB950\">&#x2714;</span>  All done!" "$done_body"
fi
