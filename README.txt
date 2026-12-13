USB App Installer 1.37.1
========================

Start: double-click Start.cmd and accept the administrator prompt.

Start as an .exe: double-click Make-Exe.cmd once. It creates
"USB App Installer for Windows.exe" in this folder; from then on start the app with it.

Setup program: double-click Make-Setup.cmd once. It creates
"USB App Installer Setup.exe", a single program that asks which USB drive
to install to. Keep a Repo folder next to it to copy the installers too.

Install to a USB stick without the setup program: double-click Install-To-USB.cmd, pick the drive and
press Install. It copies everything and builds the .exe on the stick.

By hand instead: copy the CONTENTS of this folder to the top level of the
stick (so autorun.inf and the .exe sit directly on the drive). The drive then
shows the app's name and icon. Windows does not allow programs to start by
themselves from a USB stick, so you still open the drive and double-click the .exe.

Folders
  App\   the program (Installer.ps1) and translations (lang\)
  Data\  app list, saved sets, settings, log
  Extras\ your own files for after-install tasks (settings, licence files, scripts)
  Repo\  the installers (created on first start, filled by "Check and update")

First use
  1. Put the whole USBAppInstaller folder on the USB stick.
  2. On a PC with internet, start it, tick the apps you want on the stick and
     press "Check and update". It checks for the newest versions and offers to
     download them. With nothing ticked, it checks every app in the list.
  3. On any PC, tick the apps you want and press "Install selected".
     Installing needs no internet.

Checking and downloading need Windows 10/11 with winget (App Installer).
Installing from the stick does not need winget.

If the app does not start: double-click Start-Debug.cmd. It starts the app with
visible windows and writes every step to Data\start-log.txt. Errors are also
saved in Data\error.txt.

After-install tasks
  Edit app -> "Run after install" takes one command that runs after that
  app installs successfully. It starts in the Extras folder.
  Example:  copy /y "{extras}\notepad-config.xml" "%APPDATA%\Notepad++\config.xml"

Cleaner (App Data Cleaner)
  The "Cleaner" button in the toolbar finds old app data on the PC the stick is
  plugged into: leftovers of uninstalled apps, caches and temp files, old log/dump
  files and the largest folders. Nothing is removed until you tick it. Ticked
  items go to the Recycle Bin, or are deleted for good if you choose that. It runs straight from the stick and needs
  nothing installed. The code is in App\Cleaner.ps1.

Language
  The globe button next to Settings switches between the available languages.
  The app restarts in the new language.

Updating the app
  The app checks GitHub for a newer version when it starts (and in Settings:
  "Check for app update"). It updates the program files on the stick and keeps
  your app list, settings and downloaded installers.
