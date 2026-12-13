# USB App Installer

A portable app installer that runs completely from a USB stick. The installers live on the stick, so you can set up any Windows PC, even without internet.

![USB App Installer main window](screenshot-main.png)

## Features

- **About 100 apps**: browsers, runtimes (VC++, .NET, Java), remote tools, diagnostics, office, media, creative and development tools. You can add your own installers too.
- **Install in one go**: tick the apps you need and press **Install**. They install silently, one after another.
- **Check and update**: checks online for newer versions first, then offers to download only the apps that have one, and removes the old installers from the stick.
- **Cleaner**: finds leftovers of uninstalled apps, caches, temp files, old logs and the largest folders. Nothing is removed until you tick it. Choose the Recycle Bin or delete for good, and see a list of what was removed.
- **Drivers helper** and optional **Windows tweaks**.
- **Multiple languages**, switched with one click.
- **Linux version** that installs apps from the same stick.

## Getting started

1. Download `USB-App-Installer-1.34.0.zip` from [Releases](../../releases) and unzip it onto a USB stick.
2. Double-click `Start.cmd` and accept the administrator prompt. To get an .exe instead, run `Make-Exe.cmd` once.
3. Tick the apps you want and press **Check and update** to download them to the stick.
4. On any PC, tick the apps and press **Install selected**. No internet needed.

## Requirements

- Windows 10 or 11
- Downloading and checking for updates use winget (App Installer). Installing from the stick does not.

## Notes

The app installers are not included in this repository or the release. Each app is downloaded from its own publisher, and each app is covered by its own licence.

## Author

AG
