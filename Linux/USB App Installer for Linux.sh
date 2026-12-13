#!/usr/bin/env bash
# USB App Installer for Linux 0.5.0
# Tick the apps you want; they are installed with the system's own package tools.
# Start it in a terminal:   bash "USB App Installer for Linux.sh"
# Made for Ubuntu, Linux Mint and Debian; on other systems it uses Flatpak.
# Apps marked "on stick" install from the packages folder next to this script, without internet
# (fill that folder on a Windows PC with "Get Linux installers.cmd"). The rest need internet.
# Test without installing anything:   DRY_RUN=1 bash "USB App Installer for Linux.sh"

VERSION="0.5.0"
TITLE="USB App Installer for Linux $VERSION"
LOG="${TMPDIR:-/tmp}/usb-app-installer-linux.log"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"
PKG="$HERE/packages"

# name | category | apt package(s) | flatpak id | special | file in the packages folder
APPS=(
"Firefox|Browsers|firefox|org.mozilla.firefox||firefox.tar.xz"
"Google Chrome|Browsers||com.google.Chrome|chrome|google-chrome.deb"
"Brave|Browsers||com.brave.Browser||brave.deb"
"Thunderbird (email)|Communication|thunderbird|org.mozilla.Thunderbird||thunderbird.tar.xz"
"Discord|Communication||com.discordapp.Discord||discord.deb"
"Telegram Desktop|Communication||org.telegram.desktop||telegram.tar.xz"
"LibreOffice|Office|libreoffice|org.libreoffice.LibreOffice||libreoffice.AppImage"
"Obsidian|Office||md.obsidian.Obsidian||obsidian.deb"
"Visual Studio Code|Development||com.visualstudio.code||vscode.deb"
"Steam|Games||com.valvesoftware.Steam||steam.deb"
"Heroic Games Launcher|Games||com.heroicgameslauncher.hgl||heroic.deb"
"Zoom|Communication||us.zoom.Zoom||zoom.deb"
"TeamViewer (remote help)|Utilities||com.teamviewer.TeamViewer||teamviewer.deb"
"RustDesk (remote help)|Utilities||com.rustdesk.RustDesk||rustdesk.deb"
"Bitwarden (passwords)|Utilities||com.bitwarden.desktop||bitwarden.deb"
"KeePassXC (passwords)|Utilities|keepassxc|org.keepassxc.KeePassXC||keepassxc.AppImage"
"balenaEtcher (write USB images)|Utilities||||etcher.deb"
"Angry IP Scanner|Utilities||org.angryip.ipscan||ipscan.deb"
"LocalSend (send files nearby)|Utilities||org.localsend.localsend_app||localsend.deb"
"Joplin (notes)|Office||net.cozic.joplin_desktop||joplin.AppImage"
"Minecraft Launcher|Games||com.mojang.Minecraft||minecraft.deb"
"Lutris|Games|lutris|net.lutris.Lutris||lutris.deb"
)

say()  { printf '%s\n' "$*"; }
log()  { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }
have() { command -v "$1" >/dev/null 2>&1; }

run() {
    # run a command, or only show it in a dry run
    if [ -n "$DRY_RUN" ]; then say "   (dry run) $*"; return 0; fi
    log "RUN $*"
    "$@" >> "$LOG" 2>&1
}

SUDO=""
need_root() {
    [ -n "$DRY_RUN" ] && return 0
    if [ "$(id -u)" -ne 0 ]; then
        if have sudo; then
            SUDO="sudo"
            say "Administrator rights are needed to install software."
            sudo -v || { say "Could not get administrator rights. Nothing was installed."; exit 1; }
        else
            say "Please start this script as root (sudo is not installed)."; exit 1
        fi
    fi
}

HAS_APT=""; have apt-get && HAS_APT=1
APT_UPDATED=""
apt_has() { [ -n "$HAS_APT" ] && apt-cache show "$1" >/dev/null 2>&1; }

apt_install() {
    if [ -z "$APT_UPDATED" ]; then
        say "   Refreshing the package list..."
        run $SUDO apt-get update
        APT_UPDATED=1
    fi
    run $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
}

FLATPAK_READY=""
flatpak_setup() {
    [ -n "$FLATPAK_READY" ] && return 0
    if ! have flatpak; then
        say "   Flatpak is needed for this app; installing it first..."
        if [ -n "$HAS_APT" ]; then apt_install flatpak || return 1
        elif have dnf; then run $SUDO dnf install -y flatpak || return 1
        elif have pacman; then run $SUDO pacman -S --noconfirm flatpak || return 1
        elif have zypper; then run $SUDO zypper --non-interactive install flatpak || return 1
        else say "   Flatpak is not installed and this system's package tool is not known."; return 1
        fi
    fi
    run $SUDO flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo || return 1
    FLATPAK_READY=1
}

flatpak_install() {
    flatpak_setup || return 1
    run $SUDO flatpak install -y --noninteractive flathub "$1"
}

install_chrome_deb() {
    # Google's own package for Debian-type systems; it also adds Google's update source
    local deb="${TMPDIR:-/tmp}/google-chrome-stable_current_amd64.deb"
    [ "$(uname -m)" = "x86_64" ] || return 1
    if have wget; then run wget -q -O "$deb" "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb" || return 1
    elif have curl; then run curl -fsSL -o "$deb" "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb" || return 1
    else return 1
    fi
    apt_install "$deb"
}

make_menu_entry() {
    # $1 file name, $2 shown name, $3 program, $4 icon
    local d="/usr/share/applications/$1"
    if [ -n "$DRY_RUN" ]; then say "   (dry run) write menu entry $d"; return 0; fi
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s %%u\nIcon=%s\nTerminal=false\nCategories=Network;\n' "$2" "$3" "$4" | $SUDO tee "$d" >/dev/null
}

install_tarball() {
    # $1 archive, $2 target folder, $3 program inside it, $4 command name, $5 menu name, $6 icon inside it, $7 menu file
    run $SUDO rm -rf "$2"
    run $SUDO mkdir -p "$2" || return 1
    run $SUDO tar -xf "$1" -C "$2" --strip-components=1 || return 1
    run $SUDO ln -sf "$2/$3" "/usr/local/bin/$4"
    local icon="$4"; [ -n "$6" ] && icon="$2/$6"
    make_menu_entry "$7" "$5" "$2/$3" "$icon"
    return 0
}

install_appimage() {
    # $1 AppImage file, $2 short name, $3 menu name. Unpacked to /opt so it runs without FUSE.
    local dest="/opt/usb-apps/$2" tmpd="${TMPDIR:-/tmp}/uai-appimage-$2"
    run rm -rf "$tmpd"
    run mkdir -p "$tmpd" || return 1
    run cp "$1" "$tmpd/app.AppImage" || return 1
    run chmod 755 "$tmpd/app.AppImage"
    run bash -c 'cd "$1" && ./app.AppImage --appimage-extract >/dev/null' _ "$tmpd" || { say "   The package could not be unpacked."; return 1; }
    run $SUDO mkdir -p /opt/usb-apps || return 1
    run $SUDO rm -rf "$dest"
    run $SUDO cp -a "$tmpd/squashfs-root" "$dest" || return 1
    run $SUDO chmod -R a+rX "$dest"
    run rm -rf "$tmpd"
    make_menu_entry "usb-$2.desktop" "$3" "$dest/AppRun" "$dest/.DirIcon"
    return 0
}

install_offline() {
    # $1 = file in the packages folder, $2 = app name; returns 0 when installed from the stick
    local src="$PKG/$1" tmp
    [ -f "$src" ] || return 1
    say "   Installing from the stick, no download..."
    case "$1" in
        *.deb)
            [ -n "$HAS_APT" ] || { say "   This file is for Ubuntu, Mint and Debian only."; return 1; }
            tmp="${TMPDIR:-/tmp}/uai-$1"
            run cp "$src" "$tmp" || return 1
            run chmod 644 "$tmp"
            if run $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y "$tmp"; then return 0; fi
            say "   It needs extra system packages that are not on this PC; those need internet."
            return 1 ;;
        firefox.tar.xz)
            install_tarball "$src" /opt/firefox-usb firefox firefox "Firefox" browser/chrome/icons/default/default128.png firefox-usb.desktop
            return $? ;;
        thunderbird.tar.xz)
            install_tarball "$src" /opt/thunderbird-usb thunderbird thunderbird "Thunderbird" chrome/icons/default/default128.png thunderbird-usb.desktop
            return $? ;;
        telegram.tar.xz)
            install_tarball "$src" /opt/telegram-usb Telegram telegram-desktop "Telegram Desktop" "" telegram-usb.desktop
            return $? ;;
        *.AppImage)
            install_appimage "$src" "${1%.AppImage}" "$2"
            return $? ;;
    esac
    return 1
}

install_one() {
    # $1 = one line of APPS; returns 0 when installed
    local name cat apt fp special file
    IFS='|' read -r name cat apt fp special file <<< "$1"
    say ""
    say "== $name"
    if [ -n "$file" ] && [ -f "$PKG/$file" ]; then
        if install_offline "$file" "$name"; then return 0; fi
        say "   Trying the online way instead."
    fi
    if [ "$special" = "chrome" ] && [ -n "$HAS_APT" ]; then
        if install_chrome_deb; then return 0; fi
        say "   The Google package did not install; trying Flatpak."
    fi
    if [ -n "$apt" ] && [ -n "$HAS_APT" ]; then
        local ok=1 p
        for p in $apt; do apt_has "$p" || ok=""; done
        if [ -n "$ok" ] || [ -n "$DRY_RUN" ]; then
            # shellcheck disable=SC2086
            if apt_install $apt; then return 0; fi
            say "   apt could not install it."
        fi
    fi
    if [ -n "$fp" ]; then
        if flatpak_install "$fp"; then return 0; fi
    fi
    if [ -z "$apt" ] && [ -z "$fp" ]; then
        say "   This app installs only from the stick. Its file is not in the packages folder yet."
    fi
    return 1
}

choose_whiptail() {
    local args=() i=0 line name cat apt fp special file mark
    for line in "${APPS[@]}"; do
        IFS='|' read -r name cat apt fp special file <<< "$line"
        mark=""; [ -n "$file" ] && [ -f "$PKG/$file" ] && mark="  (on stick)"
        args+=("$i" "$(printf '%-13s %s%s' "$cat" "$name" "$mark")" "OFF")
        i=$((i+1))
    done
    whiptail --title "$TITLE" --separate-output \
        --checklist "Space ticks an app, Enter starts the install, Esc cancels." 24 72 16 \
        "${args[@]}" 3>&1 1>&2 2>&3
}

choose_plain() {
    local i=0 line name cat apt fp special file mark
    say "$TITLE" >&2
    say "" >&2
    for line in "${APPS[@]}"; do
        IFS='|' read -r name cat apt fp special file <<< "$line"
        mark=""; [ -n "$file" ] && [ -f "$PKG/$file" ] && mark="  (on stick)"
        printf '%3d  %-13s %s%s\n' "$((i+1))" "$cat" "$name" "$mark" >&2
        i=$((i+1))
    done
    say "" >&2
    printf 'Type the numbers of the apps to install, with spaces between (or "all"), then Enter: ' >&2
    local answer n
    read -r answer
    if [ "$answer" = "all" ]; then
        for ((n=0; n<${#APPS[@]}; n++)); do echo "$n"; done
        return 0
    fi
    for n in $answer; do
        case "$n" in ''|*[!0-9]*) continue ;; esac
        [ "$n" -ge 1 ] && [ "$n" -le "${#APPS[@]}" ] && echo "$((n-1))"
    done
}

main() {
    : > "$LOG" 2>/dev/null || LOG=/dev/null
    log "$TITLE started on $(uname -srm)"
    local picks
    if [ -n "$PICK" ]; then picks="$(printf '%s\n' $PICK)"
    elif have whiptail && [ -t 0 ]; then picks="$(choose_whiptail)" || { say "Cancelled. Nothing was installed."; exit 0; }
    else picks="$(choose_plain)"
    fi
    if [ -z "$picks" ]; then say "No apps were ticked. Nothing was installed."; exit 0; fi

    need_root
    local ok=() bad=() idx name
    while IFS= read -r idx; do
        [ -n "$idx" ] || continue
        name="${APPS[$idx]%%|*}"
        if install_one "${APPS[$idx]}"; then ok+=("$name"); say "   OK"; else bad+=("$name"); say "   FAILED"; fi
    done <<< "$picks"

    say ""
    say "Finished. Installed: ${#ok[@]}, failed: ${#bad[@]}."
    [ "${#ok[@]}"  -gt 0 ] && printf '  [OK]   %s\n' "${ok[@]}"
    [ "${#bad[@]}" -gt 0 ] && printf '  [FAIL] %s\n' "${bad[@]}"
    [ "${#bad[@]}" -gt 0 ] && say "Details are in $LOG"
    [ -n "$FLATPAK_READY" ] && say "Apps installed through Flatpak may only appear in the menu after you log out and in again."
    return 0
}

main "$@"
