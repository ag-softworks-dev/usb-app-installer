#!/usr/bin/env bash
# Starts USB App Installer for Linux in a window. If that is not possible on this
# system, it starts the terminal version instead.
#   bash "Start USB App Installer.sh"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if command -v python3 >/dev/null 2>&1 && { [ -n "$DISPLAY" ] || [ -n "$WAYLAND_DISPLAY" ]; }; then
    python3 "$HERE/usb-app-installer-gui.py"
    code=$?
    [ "$code" -ne 3 ] && exit "$code"
    echo
fi
exec bash "$HERE/USB App Installer for Linux.sh"
