USB App Installer for Linux 0.5.0
=================================

What it is
  A tick list of apps for a Linux PC. The apps are installed with the system's own
  package tools (apt, or Flatpak when apt does not have the app), so they also get
  updates the normal way afterwards.

How to start it
  1. Plug in the stick and open it in the file manager.
  2. Right-click an empty place in the window and choose "Open in Terminal".
  3. Type this line and press Enter:

       bash "USB App Installer for Linux.sh"

  4. A window opens. Pick a category on the left, tick apps, press "Install selected".
     It asks for your password once, then shows the progress.

  If the window cannot open on that system, the same list appears inside the
  terminal instead: tick with Space, press Enter to install.

Installing without internet
  All 22 apps in the list are carried on the stick, among them Chrome, Firefox, Brave,
  Thunderbird, LibreOffice, VS Code, Discord, Telegram, Zoom, Steam and TeamViewer.
  On a Windows PC with internet, press "Linux" in USB App Installer for Windows, or
  open this Linux folder and double-click "Get Linux installers.cmd". It downloads the
  files into the "packages" folder (about 2 GB in total).
  On a Linux PC those apps are then marked "On stick" and install with no download.
  Apps that come as a .deb file may still need a few system packages from the internet
  on a freshly installed Linux. Firefox, Thunderbird, Telegram, LibreOffice, KeePassXC
  and Joplin need nothing.

Good to know
  - Made for Ubuntu, Linux Mint and Debian. On other systems it uses Flatpak only.
  - To see what it would do without installing anything:
       DRY_RUN=1 bash "Start USB App Installer.sh"
  - If something fails, the details are in /tmp/usb-app-installer-linux.log
