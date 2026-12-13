# USB App Installer

A portable app installer that runs completely from a USB stick. The installers live on the stick, so you can set up any Windows PC, even without internet.

![USB App Installer main window](screenshot-main.png)

## What you can do with it

- **Set up a new or freshly reinstalled PC in minutes**: plug in the stick, tick the apps you always use (or a saved set) and install them all in one go, without clicking through every setup.
- **Install apps on PCs without internet**: the installers are already on the stick, so offline PCs, new PCs before network setup or slow connections are no problem.
- **Keep your app collection up to date**: one button checks for newer versions and downloads only what changed, so the stick always has current installers.
- **Fix and tidy up someone's PC**: install diagnostic and remote-help tools, update drivers, apply useful Windows tweaks and clean out leftover app data, caches and old logs to free up space.
- **Save your own setups**: save sets of apps (for example "Office PC", "Gaming PC", "Tech tools") and add your own installers with silent install options and after-install tasks.
- **Carry it everywhere**: everything runs from the stick, nothing needs to be installed on the PC first.

## Features

- **About 100 apps**: browsers, runtimes (VC++, .NET, Java), remote tools, diagnostics, office, media, creative and development tools. You can add your own installers too.
- **Install in one go**: tick the apps you need and press **Install**. They install silently, one after another.
- **Check and update**: checks online for newer versions first, then offers to download only the apps that have one, and removes the old installers from the stick.
- **Cleaner**: finds leftovers of uninstalled apps, caches, temp files, old logs and the largest folders. Nothing is removed until you tick it. Choose the Recycle Bin or delete for good, and see a list of what was removed.
- **Drivers helper** and optional **Windows tweaks**.
- **Multiple languages**, switched with one click.
- **Linux version** that installs apps from the same stick. *Still in development: some things may not work properly yet.*

## Getting started

1. Download **USB-App-Installer-Setup-1.34.0.exe** from the [latest release](https://github.com/ag-softworks-dev/usb-app-installer/releases/latest).
2. Plug in a USB stick and run the setup. Pick the stick: it is formatted first (everything on it is erased), then the app is copied onto it.
3. Open the stick and start **USB App Installer for Windows.exe**. Tick the apps you want and press **Check and update** to download them to the stick.
4. On any PC, tick the apps and press **Install selected**. No internet needed.

Windows may show "Windows protected your PC" because the setup is not signed. Click **More info**, then **Run anyway**.

## Requirements

- Windows 10 or 11
- Downloading and checking for updates use winget (App Installer). Installing from the stick does not.

## Notes

The app installers are not included in this repository or the release. Each app is downloaded from its own publisher, and each app is covered by its own licence.

## Author

AG
