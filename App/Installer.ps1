#requires -version 5.1
# USB App Installer - portable bulk app installer that works from a USB stick.
# This file must stay plain ASCII. Translations live in App\lang\*.json (UTF-8).

$ErrorActionPreference = 'Stop'
$AppTitle   = 'USB App Installer'
$AppEdition = 'for Windows'
$ExeName    = 'USB App Installer for Windows.exe'
$AppVersion = '1.37.1'
$UpdateRepo = 'ag-softworks-dev/usb-app-installer'
$ScriptPath = $MyInvocation.MyCommand.Path
$AppDir     = Split-Path -Parent $ScriptPath
$Root       = Split-Path -Parent $AppDir
$DataDir    = Join-Path $Root 'Data'
$TmpDir     = Join-Path $DataDir 'tmp'
$ExtrasDir  = Join-Path $Root 'Extras'

# Anything that goes wrong outside a window is written to Data\error.txt and shown, instead of failing silently.
trap {
    $m = $_.Exception.Message + "`r`n" + $_.ScriptStackTrace
    try {
        if (-not (Test-Path -LiteralPath $DataDir)) { [void][IO.Directory]::CreateDirectory($DataDir) }
        [IO.File]::WriteAllText((Join-Path $DataDir 'error.txt'), $m)
    } catch { }
    try {
        Add-Type -AssemblyName PresentationFramework
        [void][System.Windows.MessageBox]::Show($m, 'USB App Installer', 'OK', 'Error')
    } catch { }
    exit 1
}

# ---------------------------------------------------------------- elevation
function Write-EarlyLog([string]$text) {
    try {
        if (-not (Test-Path -LiteralPath $DataDir)) { [void][IO.Directory]::CreateDirectory($DataDir) }
        $line = '{0}  {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $text
        [IO.File]::AppendAllText((Join-Path $DataDir 'log.txt'), $line + "`r`n", [Text.Encoding]::UTF8)
        [IO.File]::AppendAllText((Join-Path $DataDir 'start-log.txt'), ('{0}  [pid {1}] {2}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss.fff'), $PID, $text) + "`r`n")
    } catch { }
}

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-EarlyLog 'Launch: asking Windows for administrator rights'
    try {
        $target = $ScriptPath
        $runPath = Join-Path $AppDir 'Run.ps1'
        if (Test-Path -LiteralPath $runPath) { $target = $runPath }
        $style = 'Hidden'; $extra = ''
        if ($global:UaiDebug -and $target -eq $runPath) { $style = 'Normal'; $extra = ' -DebugMode' }
        Start-Process powershell.exe -Verb RunAs -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle {0} -File "{1}"{2}' -f $style, $target, $extra)
        Write-EarlyLog 'Launch: administrator request accepted, starting the app'
    } catch {
        Write-EarlyLog ('Launch: administrator request declined or failed: ' + $_.Exception.Message)
        try {
            Add-Type -AssemblyName PresentationFramework
            [void][System.Windows.MessageBox]::Show("USB App Installer needs administrator rights to install programs.`r`n`r`nThe request was declined or did not get an answer. Start the app again and choose Yes on the Windows prompt. If no prompt appeared, look for a flashing shield icon on the taskbar.", 'USB App Installer', 'OK', 'Warning')
        } catch { }
    }
    exit
}
Write-EarlyLog 'Launch: running with administrator rights, loading'

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Data
Add-Type -AssemblyName System.Drawing

# Only one copy of the app at a time.
$script:Mutex = New-Object System.Threading.Mutex($false, 'Global\USBAppInstaller_SingleInstance')
$gotMutex = $false
try { $gotMutex = $script:Mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $gotMutex = $true }
if (-not $gotMutex) {
    [void][System.Windows.MessageBox]::Show('USB App Installer is already running. Look for its window on the taskbar.', 'USB App Installer', 'OK', 'Information')
    exit
}

# ---------------------------------------------------------------- strings
$script:L = @{
    search = 'Search:'
    update_repo = 'Check and update'
    msg_dl_all = 'No apps are ticked. Download or update all {0} apps?'
    offer_q = 'Newer versions were found for {0} apps:'
    offer_more = '...and {0} more'
    offer_new = 'not on the stick yet'
    offer_dl = 'Download them to the stick now? The old versions are removed.'
    offer_none = 'All checked apps on the stick are up to date.'
    offer_title = 'Download to the USB stick'
    offer_head = 'Tick the apps to download to the stick.'
    offer_grp_upd = 'Newer version available ({0})'
    offer_grp_new = 'Not on the stick yet ({0})'
    offer_sel_all = 'Select all'
    offer_sel_none = 'Select none'
    offer_go = 'Download ticked'
    offer_cancel = 'Not now'
    check_updates = 'Check'
    tip_download = 'Check online for newer versions first, then offer to download only the apps that have one. With nothing ticked, all apps are checked.'
    tip_check = 'Check online for newer versions without downloading anything.'
    stat_usb = 'On USB'
    stat_upd = 'Updates available'
    stat_pc = 'On this PC'
    stat_repo = 'Repository'
    stat_of = '{0} of {1}'
    filter = 'Filter'
    st_pc_short = 'PC update ({0})'
    st_pc_old = 'This PC has an older version ({0})'
    add_app = 'Add'
    edit_app = 'Edit'
    settings = 'Settings'
    categories = 'Categories'
    tw_netfx3_name = 'Turn on .NET Framework 3.5'
    tw_netfx3_desc = 'Turns on the Windows feature .NET Framework 3.5 (which includes 2.0 and 3.0), needed by some older programs. Windows downloads it, so this needs internet. Takes a few minutes.'
    tw_cat_fix = 'PC fix'
    fix_ready = 'Run when needed'
    fix_started = 'Started'
    fix_confirm = 'Run this fix? It opens its own command window and shows the progress there.'
    fix_running = 'The fix is running in its own window. Wait until it says it is finished.'
    fix_all_done = 'All done. You can close this window.'
    sys_tweaks = 'Windows tweaks and PC fixes ({0})'
    tw_sfc_name = 'Check and repair Windows system files'
    tw_sfc_desc = 'Runs the Windows System File Checker. It finds damaged or missing system files and replaces them. Takes 10 to 30 minutes.'
    tw_dism_name = 'Repair the Windows image (DISM)'
    tw_dism_desc = 'Repairs the Windows component store that System File Checker uses. Run it when the system file check cannot fix everything. Needs internet; takes 10 to 30 minutes.'
    tw_chkdsk_name = 'Scan the Windows drive for errors'
    tw_chkdsk_desc = 'Scans the Windows drive for file system errors while Windows keeps running. It only reports problems; it does not change anything.'
    tw_dnsflush_name = 'Clear the DNS cache'
    tw_dnsflush_desc = 'Clears saved website addresses. Helps when one website does not open or opens an old address.'
    tw_netreset_name = 'Reset the network settings'
    tw_netreset_desc = 'Resets the Windows network stack (Winsock and TCP/IP) and clears the DNS cache. Helps with "no internet" problems. Manually set IP addresses are removed, and the PC must be restarted afterwards.'
    tw_spooler_name = 'Fix stuck printing'
    tw_spooler_desc = 'Stops the print service, deletes the stuck print jobs and starts the service again.'
    tw_wureset_name = 'Reset Windows Update'
    tw_wureset_desc = 'Stops the update services, renames the Windows Update download folders so Windows builds them again, and starts the services. Helps when updates fail or hang. The update history list is cleared.'
    tw_tempclean_name = 'Delete temporary files'
    tw_tempclean_desc = 'Deletes files in your temporary folder and the Windows temporary folder. Files that are in use are skipped.'
    tw_iconcache_name = 'Rebuild the icon cache'
    tw_iconcache_desc = 'Restarts File Explorer and rebuilds the icon cache. Fixes blank or wrong icons. Open folder windows are closed.'
    tw_timesync_name = 'Fix the clock (sync time)'
    tw_timesync_desc = 'Starts the Windows time service and synchronises the clock with the internet time server.'
    categories_cap = 'CATEGORIES'
    sys_drivers = 'System drivers ({0})'
    back_apps = 'Back to apps'
    suite = 'Technician Suite'
    reset = 'Reset'
    set_new = '+ New'
    set_delete = 'Delete this set'
    set_delete_q = 'Delete the saved set "{0}"? The apps themselves stay.'
    tip_reset = 'Show all apps and clear the search and filter'
    tip_set_new = 'Save the ticked apps as a new set'
    all_apps = 'All apps'
    saved_sets = 'Saved sets'
    col_app = 'App'
    col_cat = 'Category'
    col_usb = 'USB version'
    col_pc = 'PC version'
    col_status = 'Status'
    select_all = 'Select all / none'
    save_set = 'Save as set'
    install_sel = 'Install selected'
    stop = 'Stop'
    n_selected = '{0} selected'
    repo_info = '{0}'
    net_yes = 'Internet available'
    net_no = 'No internet'
    st_none = 'Not downloaded'
    st_ready = 'Ready'
    st_new = 'Newer available ({0})'
    st_queued = 'Queued'
    st_installing = 'Installing...'
    st_done = 'Installed'
    st_fail = 'Failed (code {0})'
    st_skip = 'Skipped (already installed)'
    st_checking = 'Checking...'
    st_downloading = 'Downloading...'
    st_updated = 'Updated'
    st_uptodate = 'Up to date'
    st_dlfail = 'Download failed'
    st_nosrc = 'Source file is not on this PC'
    st_findid = 'Looking up the app in the catalogue...'
    dl_now = 'Downloading: {0}'
    upd_dl_all = 'Download all updates ({0})'
    upd_inst_all = 'Install all updates on this PC ({0})'
    upd_nothing = 'There is nothing to update.'
    msi_1603 = 'the installer stopped with an error. Often the app is running or a different version is installed: close the app (or uninstall the old version) and try again.'
    msi_1618 = 'another installation is running. Wait until it finishes and try again.'
    msi_1638 = 'a different version of this app is already installed. Uninstall it first.'
    msi_newer = 'a newer version is already installed.'
    msi_reboot = 'Windows needs a restart before this app can be installed.'
    upd_btn = 'Check for app update'
    upd_q = 'A new version of USB App Installer is available: {0} (you have {1}).'
    upd_q2 = 'Update the app on this stick now? Your app list, settings and downloaded installers are kept. The app closes and starts again by itself.'
    upd_none = 'You have the newest version ({0}).'
    upd_fail = 'Could not check for an app update: {0}'
    upd_failed = 'The app update did not work: {0}'
    upd_done = 'USB App Installer was updated to version {0}.'
    upd_busy = 'Wait until the current task has finished, then update the app.'
    dl_of = '{0} of {1}'
    dl_speed = '{0}/s'
    dl_starting = 'starting...'
    st_idmissing = 'Not found in the catalogue: set the ID with Edit'
    st_checkfail = 'Check failed'
    st_unsupported = 'Cannot install automatically'
    st_nofile = 'Installer file missing'
    job_progress = '{0} of {1}: {2}'
    job_stopping = 'Stopping after the current step...'
    job_install_end = 'Finished. Installed: {0}, failed: {1}, skipped: {2}.'
    job_update_end = 'Repository update finished. Updated: {0}, failed: {1}.'
    job_check_end = 'Check finished. Newer versions available: {0}.'
    restore_point = 'Creating restore point...'
    msg_none_selected = 'Tick at least one app first.'
    msg_no_winget = 'winget was not found on this PC, so catalogue apps cannot be checked or downloaded here. Use a Windows 10/11 PC that has App Installer (winget).'
    msg_no_net = 'This PC has no internet connection. Updating the repository needs internet.'
    msg_nothing_to_update = 'There is nothing to update.'
    msg_restart_needed = 'Theme and language changes apply the next time you start the app.'
    msg_confirm_remove = 'Remove "{0}" from the list and delete its installer from the repository?'
    msg_confirm_restart = 'Installation finished. Restart this PC now?'
    msg_confirm_close = 'A job is still running. Close anyway?'
    msg_name_required = 'Enter a name.'
    msg_file_required = 'Choose an installer file.'
    msg_bad_id = 'That does not look like a valid winget ID.'
    msg_exists = 'This app is already in the list.'
    msg_download_now = 'Added. Download the installer to the repository now?'
    msg_set_name = 'Name for this set:'
    msg_new_name = 'New name:'
    msg_imported = 'Imported {0} apps. Run Update repository to download their installers.'
    msg_exported = 'App list exported.'
    msg_bad_file = 'That file could not be read as an app list.'
    msg_summary = 'Summary'
    add_title = 'Add app'
    add_catalog = 'From the online catalogue (winget)'
    add_search = 'Search'
    add_results = 'Results'
    add_manual = 'Or paste a winget ID, or a link from the browser (winstall.app or winget.run):'
    add_web = 'Search in browser'
    tip_add_web = 'Opens the app catalogue website in your browser. Find the app there, copy its page link or ID and paste it below.'
    add_web_dl = 'Find download page'
    tip_add_web_dl = 'Searches the web for the app download page. Copy the download link, then use Add custom installer and paste it there.'
    add_web_hint = 'Tip: found an app in the browser? Copy its page link and paste it below.'
    add_category = 'Category:'
    add_from_catalog = 'Add from catalogue'
    add_custom = 'Custom app'
    add_custom_hint = 'Use your own installer file (.exe, .msi, .msix).'
    add_custom_btn = 'Add custom installer...'
    add_searching = 'Searching...'
    add_no_results = 'No results. You can still type the winget ID by hand.'
    close = 'Close'
    app_title_new = 'Custom app'
    app_title_edit = 'Edit app'
    f_name = 'Name:'
    f_category = 'Category:'
    f_file = 'Installer file:'
    f_browse = 'Browse...'
    f_silent = 'Silent install switches:'
    f_detect = 'Installed-name pattern:'
    f_detect_hint = 'Used to see if the app is already on a PC. * means any text.'
    f_url = 'Download link for updates (optional):'
    f_winget = 'winget ID:'
    remove = 'Remove app'
    save = 'Save'
    cancel = 'Cancel'
    ok = 'OK'
    set_title = 'Settings'
    sec_install = 'Installing'
    s_silent = 'Install silently (do not show installer windows)'
    s_if_installed = 'If the app is already on the PC:'
    s_skip = 'Skip it, unless the stick has a newer version'
    s_reinstall = 'Install anyway (reinstall or upgrade)'
    s_on_fail = 'If one install fails:'
    s_continue = 'Continue with the rest'
    s_stop = 'Stop'
    s_restore = 'Create a Windows restore point before installing'
    s_after = 'After finishing:'
    s_after_nothing = 'Do nothing'
    s_after_summary = 'Show a summary'
    s_after_restart = 'Offer to restart the PC'
    sec_repo = 'Repository'
    s_repo_path = 'Repository folder (relative to the stick, or a full path):'
    s_arch = 'Preferred architecture:'
    s_locale = 'Preferred installer language (for example en-US or lv-LV, empty = default):'
    s_backup = 'Keep the previous installer version as a backup'
    s_autocheck = 'Check for newer versions on start when internet is available'
    sec_look = 'Look and language'
    s_theme = 'Theme:'
    s_light = 'Light'
    s_dark = 'Dark'
    s_lang = 'Language:'
    tip_lang = 'Switch the language. The app restarts in the new language.'
    msg_lang_busy = 'Wait until the current task has finished, then switch the language.'
    sec_sets = 'Saved sets and categories'
    s_rename = 'Rename'
    s_delete = 'Delete'
    s_cat_rename = 'Rename category:'
    sec_other = 'Other'
    s_log = 'Keep a log file on the stick'
    s_open_log = 'Open log'
    s_export = 'Export app list...'
    s_import = 'Import app list...'
    cat_other = 'Other'
    copy = 'Copy'
    flt_usb = 'Showing only apps that are on the USB'
    flt_upd = 'Showing only apps with updates'
    flt_pc = 'Showing only apps installed on this PC'
    flt_clear = 'Clear filter'
    prog_install = 'Installing selected apps'
    prog_update = 'Downloading to the USB'
    prog_usb = 'Copying to the USB drive'
    prog_done = 'Done'
    prog_prep = 'Preparing...'
    ins_check = 'Check'
    tw_col_name = 'Tweak'
    tw_col_desc = 'What it does'
    tw_type = 'System tweak'
    tw_category = 'Category:'
    tw_risk = 'Risk level:'
    tw_risk_low = 'Low'
    tw_risk_medium = 'Medium'
    tw_script = 'What it runs'
    tw_apply = 'Apply now'
    tw_undo = 'Undo tweak'
    tw_view = 'View script'
    tw_apply_sel = 'Apply selected tweaks'
    tw_applied = 'Applied'
    tw_not = 'Not applied'
    tw_na = 'Not available'
    tw_pick = 'Select a tweak to see what it does.'
    tw_confirm = 'Apply this tweak to this PC?'
    tw_confirm_many = 'Apply {0} tweaks to this PC?'
    tw_confirm_undo = 'Undo this tweak on this PC?'
    tw_done = 'Done. Some changes only show after you sign out and back in, or restart.'
    tw_no_undo = 'This tweak cannot be undone automatically.'
    tw_none_sel = 'Tick at least one tweak first.'
    tw_cat_privacy = 'Privacy'
    tw_cat_look = 'Appearance'
    tw_cat_system = 'System'
    tw_cat_power = 'Power'
    tw_telemetry_name = 'Reduce telemetry and data collection'
    tw_telemetry_desc = 'Sets Windows diagnostic data to the lowest level the edition allows and turns off the tracking service.'
    tw_dark_name = 'Dark mode, systemwide'
    tw_dark_desc = 'Switches Windows and apps to the dark theme for the current user.'
    tw_menu_name = 'Windows 10 style right-click menu'
    tw_menu_desc = 'Shows the full classic right-click menu. Windows 11 only; may have no effect on the newest updates.'
    tw_ext_name = 'Show file extensions'
    tw_ext_desc = 'Shows endings such as .exe and .pdf in File Explorer, which makes disguised files easier to spot.'
    tw_bloat_name = 'Remove preinstalled Windows apps'
    tw_bloat_desc = 'Uninstalls News, Weather, Solitaire, Feedback Hub, Get Help, Tips, Groove Music, Movies and TV, the Office hub and Clipchamp for the current user. Reinstall them from the Microsoft Store.'
    tw_power_name = 'Power plan: Ultimate Performance'
    tw_power_desc = 'Adds and activates the Ultimate Performance power plan. Uses more electricity; not for laptops on battery.'
    tw_hiber_name = 'Turn off hibernation'
    tw_hiber_desc = 'Deletes hiberfil.sys to free disk space. Also turns off Fast Startup.'
    st_verifying = 'Verifying...'
    st_hashbad = 'Hash does not match!'
    sha_ok = 'Matches the catalogue'
    sha_bad = 'Does NOT match the catalogue. Do not install.'
    sha_na = 'No catalogue hash to compare with'
    s_slate = 'Dark slate'
    search_ph = 'Search apps...'
    ins_usb_short = 'USB'
    ins_pc_short = 'PC'
    sha_label = 'SHA-256'
    sha_click = 'Large file. Press Calculate.'
    sha_calc = 'Calculate'
    ins_dl = 'Download'
    ins_inst = 'Install to PC'
    sel_missing = '{0} selected, {1} not on the USB yet. Press Download first.'
    tip_install = 'Installs the ticked apps on this PC. Available when every ticked app has been downloaded to the USB.'
    tip_card = 'Click to show only these apps. Click again to show all.'
    disk_info = '{0}  {1} free of {2}'
    s_accent = 'Accent colour:'
    acc_blue = 'Blue'
    acc_green = 'Green'
    acc_purple = 'Purple'
    acc_orange = 'Orange'
    sets_empty = 'No saved sets yet. Tick some apps and press Save as set.'
    version_n = 'Version {0}'
    loading = 'Loading...'
    sec_tweaks = 'Windows tweaks (this PC, current user)'
    tweaks = 'Tweaks'
    cleaner = 'Cleaner'
    tip_cleaner = 'Find old and leftover app data on this PC and move it to the Recycle Bin.'
    cleaner_missing = 'The cleaner could not be loaded (App\Cleaner.ps1).'
    linux_btn = 'Linux'
    tip_linux = 'Download Linux installer files to the stick, for USB App Installer for Linux.'
    linux_missing = 'The Linux folder was not found next to the app.'
    tweaks_title = 'Windows tweaks'
    tip_tweaks = 'Optional Windows changes for this PC, such as the Windows 10 style right-click menu.'
    tweak_menu_head = 'Right-click menu'
    tweak_menu_text = 'Windows 11 hides most right-click commands behind "Show more options". This switches to the full Windows 10 style menu for the current user. It takes effect after you sign out and back in, or restart. On the newest Windows 11 updates it may have no effect; Shift + right-click always opens the full menu.'
    menu10 = 'Use the Windows 10 style right-click menu'
    menu11 = 'Restore the Windows 11 right-click menu'
    menu_done_on = 'Done. Sign out and back in, or restart the PC, for the classic right-click menu to appear. On the newest Windows 11 updates this change may have no effect.'
    menu_done_off = 'Done. Sign out and back in, or restart the PC, to get the Windows 11 menu back.'
    menu_not11 = 'This PC is not running Windows 11, so there is nothing to change.'
    col_size = 'Size'
    n_selected_size = '{0} selected, {1}'
    ins_empty = 'Select an app to see its details.'
    ins_usb = 'On USB'
    ins_pc = 'On this PC'
    ins_latest = 'Latest online'
    ins_source = 'Source'
    ins_file = 'Installer file'
    ins_silent = 'Silent switches'
    ins_detect = 'Installed-name pattern'
    ins_post = 'After install'
    ins_open = 'Open folder'
    ins_not_dl = 'Not downloaded'
    ins_not_inst = 'Not installed'
    ins_unknown = 'Not checked yet'
    ins_custom = 'Custom installer'
    ins_none = 'None'
    drivers = 'Drivers'
    tip_drivers = 'List the devices and drivers on this PC and look a driver up on driveridentifier.com.'
    drv_title = 'Drivers on this PC'
    drv_hide_ms = 'Hide built-in Microsoft drivers'
    drv_note = 'Search opens your browser with results from driveridentifier.com for the selected device.'
    drv_search = 'Search on DriverIdentifier'
    drv_copy = 'Copy hardware ID'
    drv_devmgr = 'Open Device Manager'
    drv_col_device = 'Device'
    drv_col_class = 'Type'
    drv_col_provider = 'Driver from'
    drv_col_version = 'Version'
    drv_col_date = 'Date'
    drv_ok = 'OK'
    drv_old = 'Older than 3 years'
    drv_missing = 'No driver installed'
    drv_problem = 'Problem (code {0})'
    drv_pick = 'Select a device first.'
    s_usb = 'Copy app to a USB drive...'
    usb_title = 'Copy to USB drive'
    usb_pick = 'Drive:'
    usb_note = 'Nothing already on the drive is deleted. Files with the same name are replaced.'
    usb_copy = 'Copy'
    usb_none = 'No USB drive was found. Plug one in and try again.'
    usb_space = 'Not enough free space on {0}. Needed: {1}, free: {2}.'
    usb_copying = 'Copying to {0}...'
    usb_exe = 'Building the .exe on the drive...'
    usb_done = 'Done. The app is now on {0}. Unplug the drive and plug it back in to see its name and icon, then open it and start USB App Installer.exe.'
    usb_done_noexe = 'The files were copied to {0}, but the .exe could not be built. Start the app there with Start.cmd, or run Make-Exe.cmd on the drive.'
    usb_fail = 'Copying failed (code {0}). See the log in Settings.'
    usb_self = 'This copy of the app already runs from the top level of a drive.'
    s_hide = 'On a USB stick, hide everything except the app (works once the .exe exists)'
    f_post = 'Run after install (optional):'
    f_post_hint = 'A command that runs after a successful install. It starts in the Extras folder on the stick. {root} and {extras} are replaced with their full paths.'
    st_post = 'Running after-install task...'
    st_postfail = 'Installed, but the after-install task failed (code {0})'
    s_runpost = 'Run after-install tasks'
    msg_import_post = 'This list contains after-install commands for {0} apps. They run with administrator rights. Keep them?'
}

# ---------------------------------------------------------------- helpers
function T([string]$k) {
    if ($script:L.ContainsKey($k)) { return [string]$script:L[$k] }
    return $k
}

function Read-Text([string]$path) {
    if (Test-Path -LiteralPath $path) { return [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) }
    return ''
}

function Write-Text([string]$path, [string]$text) {
    $enc = New-Object System.Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($path, $text, $enc)
}

function Ensure-Dir([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { [void][IO.Directory]::CreateDirectory($path) }
}

function Write-Log([string]$text) {
    try {
        if ($script:S -and -not $script:S.logFile) { return }
        $line = '{0}  {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $text
        [IO.File]::AppendAllText((Join-Path $DataDir 'log.txt'), $line + "`r`n", [Text.Encoding]::UTF8)
    } catch { }
}

function Msg([string]$text, [string]$icon = 'Information') {
    [void][System.Windows.MessageBox]::Show($text, $AppTitle, 'OK', $icon)
}

function Ask([string]$text) {
    $r = [System.Windows.MessageBox]::Show($text, $AppTitle, 'YesNo', 'Question')
    return ($r -eq 'Yes')
}

function Start-Proc([string]$file, [string]$arguments, [bool]$hidden, [string]$workDir) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $file
    $psi.Arguments = $arguments
    if ($workDir) { $psi.WorkingDirectory = $workDir }
    if ($hidden) { $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true }
    else { $psi.UseShellExecute = $true }
    return [System.Diagnostics.Process]::Start($psi)
}

function Start-Cmd([string]$commandLine, [string]$outFile) {
    try {
        $od = Split-Path -Parent $outFile
        if ($od -and -not (Test-Path -LiteralPath $od)) { [void][IO.Directory]::CreateDirectory($od); Write-Log ('Created missing folder ' + $od) }
    } catch { }
    if (Test-Path -LiteralPath $outFile) { Remove-Item -LiteralPath $outFile -Force }
    $a = '/d /c "' + $commandLine + ' > "' + $outFile + '" 2>&1"'
    return (Start-Proc 'cmd.exe' $a $true $null)
}

function Test-Winget {
    return [bool](Get-Command winget.exe -ErrorAction SilentlyContinue)
}

function Test-Net {
    try { return [System.Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable() } catch { return $false }
}

function Format-Size([double]$bytes) {
    if ($bytes -ge 1GB) { return ('{0:N1} GB' -f ($bytes / 1GB)) }
    if ($bytes -ge 1MB) { return ('{0:N0} MB' -f ($bytes / 1MB)) }
    return ('{0:N0} KB' -f ($bytes / 1KB))
}

# ---------------------------------------------------------------- settings
$script:S = @{
    silent = $true
    ifInstalled = 'skip'
    onFail = 'continue'
    restorePoint = $false
    runPost = $true
    afterFinish = 'summary'
    repoPath = 'Repo'
    arch = 'x64'
    locale = ''
    keepBackup = $false
    autoCheck = $true
    appUpdate = $true
    cfgRev = '0'
    theme = 'slate'
    lang = 'en'
    logFile = $true
    hideFiles = $true
    accent = 'blue'
}

function Load-Settings {
    $p = Join-Path $DataDir 'settings.json'
    if (-not (Test-Path -LiteralPath $p)) { return }
    try {
        $o = (Read-Text $p) | ConvertFrom-Json
        foreach ($k in @($script:S.Keys)) {
            $prop = $o.PSObject.Properties[$k]
            if ($prop -and $null -ne $prop.Value) {
                if ($script:S[$k] -is [bool]) { $script:S[$k] = [bool]$prop.Value }
                else { $script:S[$k] = [string]$prop.Value }
            }
        }
    } catch { }
}

function Save-Settings {
    Write-Text (Join-Path $DataDir 'settings.json') (ConvertTo-Json -InputObject $script:S -Depth 3)
}

function Set-HelperVisibility {
    # Only when the app sits at the top level of a drive and the .exe launcher exists.
    try {
        $r = $Root.TrimEnd('\')
        if ([IO.Path]::GetPathRoot($Root).TrimEnd('\') -ne $r) { return }
        if (-not ((Test-Path -LiteralPath (Join-Path $Root $ExeName)) -or (Test-Path -LiteralPath (Join-Path $Root 'USB App Installer.exe')))) { return }
        foreach ($n in 'App', 'Data', 'Repo', 'Extras', 'Start.cmd', 'Start-Debug.cmd', 'Make-Exe.cmd', 'Make-Setup.cmd', 'Install-To-USB.cmd', 'README.txt', 'autorun.inf') {
            $p = Join-Path $Root $n
            if (-not (Test-Path -LiteralPath $p)) { continue }
            $i = Get-Item -LiteralPath $p -Force
            $hidden = (($i.Attributes -band [IO.FileAttributes]::Hidden) -ne 0)
            if ($script:S.hideFiles -and -not $hidden) { $i.Attributes = ($i.Attributes -bor [IO.FileAttributes]::Hidden) }
            if (-not $script:S.hideFiles -and $hidden) { $i.Attributes = ($i.Attributes -bxor [IO.FileAttributes]::Hidden) }
        }
    } catch { Write-Log ('Hide step failed: ' + $_.Exception.Message) }
}

function Get-RepoDir {
    $p = [string]$script:S.repoPath
    if (-not $p) { $p = 'Repo' }
    if (-not [IO.Path]::IsPathRooted($p)) { $p = Join-Path $Root $p }
    return $p
}

# ---------------------------------------------------------------- app data
$script:Apps = New-Object System.Collections.ArrayList
$script:AppById = @{}
$script:Sets = New-Object System.Collections.ArrayList
$script:Override = @{}
$script:Installed = @()

$script:AppDesc = @{
    'mozilla-firefox' = 'Web browser from Mozilla with strong privacy controls and add-ons.'
    'google-chrome' = 'Web browser from Google with account sync and a large extension store.'
    'brave-brave' = 'Chromium-based web browser that blocks ads and trackers by default.'
    '7zip-7zip' = 'File archiver that opens and creates 7z, ZIP, RAR and many other archives.'
    'microsoft-powertoys' = 'Microsoft utilities for power users: window layouts, bulk rename, color picker, quick launcher and more.'
    'voidtools-everything' = 'Finds files and folders by name instantly on NTFS drives.'
    'sharex-sharex' = 'Screenshot and screen recording tool with annotations and automatic upload.'
    'notepad-notepad' = 'Fast text and code editor with syntax highlighting and tabs.'
    'antibodysoftware-wiztree' = 'Shows what is using disk space, very quickly, with a visual tree map.'
    'realix-hwinfo' = 'Detailed hardware information and live sensor monitoring (temperatures, voltages, fan speeds).'
    'marticliment-unigetui' = 'Graphical front end for winget, Scoop, Chocolatey and other package managers.'
    'videolan-vlc' = 'Media player that plays almost any video or audio file without extra codecs.'
    'obsproject-obsstudio' = 'Screen recording and live streaming with scenes, sources and audio mixing.'
    'irfanskiljan-irfanview' = 'Small, fast image viewer with batch conversion and basic editing.'
    'thedocumentfoundation-libreoffice' = 'Free office suite: documents, spreadsheets, presentations, compatible with Microsoft Office files.'
    'obsidian-obsidian' = 'Note-taking app that keeps linked Markdown notes in local files.'
    'microsoft-visualstudiocode' = 'Code editor from Microsoft with extensions, debugging and Git support.'
    'git-git' = 'Version control system for tracking changes in source code, with Git Bash.'
    'putty-putty' = 'SSH, Telnet and serial terminal client for connecting to servers and network devices.'
    'winscp-winscp' = 'File transfer client for SFTP, SCP, FTP and S3 with a two-panel view.'
    'valve-steam' = 'Valve game store and launcher with library, friends and cloud saves.'
    'discord-discord' = 'Voice, video and text chat for communities and friends.'
    'telegram-telegramdesktop' = 'Desktop client for the Telegram messenger with cloud sync.'
    'artcraft-launcher' = 'Launcher that installs and updates ArtCraft games.'
    'epicgames-epicgameslauncher' = 'Epic Games store and launcher, including Fortnite and weekly free games.'
    'gog-galaxy' = 'GOG game launcher that can also combine libraries from other stores.'
    'ubisoft-connect' = 'Ubisoft launcher and store for Ubisoft games.'
    'electronicarts-eadesktop' = 'Electronic Arts launcher and store, the successor to Origin.'
    'blizzard-battlenet' = 'Blizzard launcher for World of Warcraft, Diablo, Overwatch and Call of Duty.'
    'amazon-games' = 'Amazon launcher for Prime Gaming titles and Amazon games.'
    'itchio-itch' = 'Launcher for indie games from itch.io.'
    'playnite-playnite' = 'Open-source library manager that shows games from all launchers in one place.'
    'heroicgameslauncher-heroicgameslauncher' = 'Open-source launcher for Epic, GOG and Amazon game libraries.'
    'nvidia-geforcenow' = 'NVIDIA cloud gaming client that streams games you own from remote servers.'
    'guru3d-afterburner' = 'Graphics card overclocking, fan control and on-screen monitoring.'
    'driveridentifier' = 'Scans the PC hardware and lists matching drivers to download.'
    'crystaldewworld-crystaldiskmark' = 'Measures read and write speed of SSDs, hard drives and USB sticks.'
    'geeks3d-furmark' = 'GPU stress test and benchmark for checking stability and cooling.'
    'geeks3d-furmark-2' = 'New version of the FurMark GPU stress test and benchmark.'
    'crystaldewworld-crystaldiskinfo' = 'Shows drive health, temperature and S.M.A.R.T. data.'
    'cpuid-cpu-z' = 'Shows processor, motherboard, memory and graphics details.'
    'techpowerup-gpu-z' = 'Shows graphics card details and live GPU sensors.'
    'cpuid-hwmonitor' = 'Reads temperatures, voltages and fan speeds from the PC sensors.'
    'alcpu-coretemp' = 'Shows the temperature and load of each CPU core.'
    'ocbase-occt-personal' = 'Stress tests for CPU, GPU, memory and power supply with error detection.'
    'piriform-speccy' = 'Summary of the hardware and operating system of the PC.'
    'finalwire-aida64-extreme' = 'Full hardware and software inventory, sensors, benchmarks and stability tests.'
    'nirsoft-bluescreenview' = 'Reads crash dump files and shows what caused a blue screen.'
    'microsoft-sysinternals-processexplorer' = 'Advanced task manager that shows processes, handles and loaded DLLs.'
    'microsoft-sysinternals-autoruns' = 'Shows everything that starts automatically with Windows and lets you disable it.'
    'jamsoftware-treesize-free' = 'Shows folder sizes to find what fills the disk.'
    'wiresharkfoundation-wireshark' = 'Network protocol analyzer for capturing and inspecting traffic.'
    'hanwha-wisenetwaveclient' = 'Client for Hanwha Wisenet WAVE video management: live view, playback and system setup.'
    'axis-axisdevicemanager' = 'Finds and manages AXIS cameras on the network: addresses, firmware, certificates and settings in bulk.'
    'axis-axisdevicecompatibilitytool' = 'Tests whether network cameras and devices work with AXIS recorders and software.'
    'exacqtechnologies-exacqvisionclient' = 'Client for exacqVision video recorders: live view, search and export.'
    'hikvision-ivms-4200' = 'Hikvision client for cameras, NVRs and access control: live view, playback and device management.'
    'hikvision-hitools-delivery' = 'Hikvision tool hub for installers: finds and activates devices (SADP), batch configuration, firmware updates and other delivery tools in one program.'
    'hikvision-sadp' = 'Finds Hikvision devices on the network, activates them and changes network settings.'
    'hanwha-wisenet-viewer' = 'Viewer for Hanwha Wisenet cameras and recorders: live view, playback and export.'
    'axis-camera-station' = 'AXIS video management software for recording, live view and playback.'
    'hikvision-ivms-4200-lite' = 'Lighter Hikvision client for live view and playback from cameras and NVRs.'
    'trikdisconfig' = 'Configuration tool for Trikdis alarm communicators, control panels and modules.'
    'amd-software-adrenalin-edition' = 'AMD Radeon graphics drivers with the settings and performance tuning app.'
    'amd-chipset-drivers' = 'Chipset drivers for AMD Ryzen motherboards, including power plans.'
    'intel-inteldriverandsupportassistant' = 'Detects Intel hardware and offers the latest Intel drivers.'
    'intel-extremetuningutility' = 'Intel tool for CPU overclocking, monitoring and stress testing.'
    'intel-processoridentificationutility' = 'Identifies an Intel processor and the technologies it supports.'
    'intel-processordiagnostictool' = 'Checks that an Intel processor works correctly.'
}

function Get-AppDesc($a) {
    if (-not $a) { return '' }
    if ($a.description) { return [string]$a.description }
    if ($script:AppDesc.ContainsKey([string]$a.id)) { return [string]$script:AppDesc[[string]$a.id] }
    return ''
}

function New-App($src) {
    $a = [ordered]@{
        id = ''; name = ''; category = ''; source = 'custom'; wingetId = ''; url = ''
        version = ''; latest = ''; file = ''; type = ''; silentArgs = ''; silentCustom = $false; detect = ''; postCmd = ''; homepage = ''; sha256 = ''; shaKey = ''; shaOk = ''; shaList = ''; description = ''
    }
    if ($src) {
        foreach ($k in @($a.Keys)) {
            $v = $null
            if ($src -is [System.Collections.IDictionary]) { if ($src.Contains($k)) { $v = $src[$k] } }
            else { $p = $src.PSObject.Properties[$k]; if ($p) { $v = $p.Value } }
            if ($null -ne $v) {
                if ($k -eq 'silentCustom') { $a[$k] = [bool]$v } else { $a[$k] = [string]$v }
            }
        }
    }
    if (-not $a.category) { $a.category = (T 'cat_other') }
    return $a
}

function New-Id([string]$base) {
    $s = ($base.ToLower() -replace '[^a-z0-9]+', '-').Trim('-')
    if (-not $s) { $s = 'app' }
    $id = $s; $n = 2
    while ($script:AppById.ContainsKey($id)) { $id = "$s-$n"; $n++ }
    return $id
}

function Register-App($app) {
    [void]$script:Apps.Add($app)
    $script:AppById[[string]$app.id] = $app
}

function Load-Apps {
    $script:Apps.Clear(); $script:AppById = @{}
    $p = Join-Path $DataDir 'apps.json'
    if (-not (Test-Path -LiteralPath $p)) { return }
    try {
        $o = (Read-Text $p) | ConvertFrom-Json
        foreach ($x in @($o)) {
            if (-not $x) { continue }
            $a = New-App $x
            if (-not $a.name) { continue }
            if (-not $a.id -or $script:AppById.ContainsKey($a.id)) { $a.id = New-Id $a.name }
            Register-App $a
        }
    } catch { Write-Log ('apps.json could not be read: ' + $_.Exception.Message) }
}

function Save-Apps {
    $p = Join-Path $DataDir 'apps.json'
    if ($script:Apps.Count -eq 0) { Write-Text $p '[]'; return }
    Write-Text $p (ConvertTo-Json -InputObject @($script:Apps.ToArray()) -Depth 4)
}

function Load-Sets {
    $script:Sets.Clear()
    $p = Join-Path $DataDir 'sets.json'
    if (-not (Test-Path -LiteralPath $p)) { return }
    try {
        $o = (Read-Text $p) | ConvertFrom-Json
        foreach ($x in @($o)) {
            if (-not $x -or -not $x.name) { continue }
            $ids = @(); foreach ($i in @($x.ids)) { if ($i) { $ids += [string]$i } }
            [void]$script:Sets.Add(@{ name = [string]$x.name; ids = $ids })
        }
    } catch { }
}

function Save-Sets {
    $p = Join-Path $DataDir 'sets.json'
    if ($script:Sets.Count -eq 0) { Write-Text $p '[]'; return }
    $out = @()
    foreach ($s in $script:Sets) { $out += [ordered]@{ name = $s.name; ids = @($s.ids) } }
    Write-Text $p (ConvertTo-Json -InputObject @($out) -Depth 4)
}

function Get-AppFile($app) {
    if (-not $app.file) { return '' }
    return (Join-Path (Get-RepoDir) $app.file)
}

function Test-AppFile($app) {
    $f = Get-AppFile $app
    return ($f -and (Test-Path -LiteralPath $f))
}

function Get-InstalledList {
    $keys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $script:InstCache = @{}
    $list = @()
    foreach ($k in $keys) {
        try {
            $items = Get-ItemProperty -Path $k -ErrorAction SilentlyContinue
            foreach ($i in @($items)) {
                if ($i -and $i.PSObject.Properties['DisplayName'] -and $i.DisplayName) {
                    $v = ''
                    if ($i.PSObject.Properties['DisplayVersion']) { $v = [string]$i.DisplayVersion }
                    $di = ''
                    if ($i.PSObject.Properties['DisplayIcon']) { $di = [string]$i.DisplayIcon }
                    $list += @{ name = [string]$i.DisplayName; version = $v; icon = $di }
                }
            }
        } catch { }
    }
    return $list
}

function Find-Installed($app) {
    $pat = [string]$app.detect
    if (-not $pat) { $pat = '*' + $app.name + '*' }
    if ($null -eq $script:InstCache) { $script:InstCache = @{} }
    if ($script:InstCache.ContainsKey($pat)) { return $script:InstCache[$pat] }
    $found = ''
    foreach ($i in $script:Installed) {
        if ($i.name -like $pat) {
            if ($i.version) { $found = [string]$i.version } else { $found = 'yes' }
            break
        }
    }
    $script:InstCache[$pat] = $found
    return $found
}

function Compare-Ver([string]$a, [string]$b) {
    # returns -1, 0, 1, or $null when the versions cannot be compared
    $ma = [regex]::Match($a, '^\d+(\.\d+){0,3}')
    $mb = [regex]::Match($b, '^\d+(\.\d+){0,3}')
    if (-not $ma.Success -or -not $mb.Success) { return $null }
    $va = $ma.Value; $vb = $mb.Value
    if ($va -notmatch '\.') { $va += '.0' }
    if ($vb -notmatch '\.') { $vb += '.0' }
    try { return ([version]$va).CompareTo([version]$vb) } catch { return $null }
}

function Test-PcOlder($app) {
    $inst = Find-Installed $app
    if (-not $inst -or $inst -eq 'yes' -or -not $app.version) { return $false }
    $c = Compare-Ver $inst ([string]$app.version)
    return ($null -ne $c -and $c -lt 0)
}

function Get-SilentDefault([string]$ext, [string]$type, [string]$manifestSilent) {
    $ext = $ext.ToLower(); $type = $type.ToLower()
    if ($ext -eq '.msi') { return '/qn /norestart' }
    if ($ext -in @('.msix', '.msixbundle', '.appx', '.appxbundle')) { return '' }
    switch ($type) {
        'inno'     { return '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-' }
        'nullsoft' { return '/S' }
        'burn'     { return '/quiet /norestart' }
        'wix'      { return '/quiet /norestart' }
        'msi'      { return '/quiet /norestart' }
    }
    if ($manifestSilent) { return $manifestSilent }
    return '/S'
}

# ---------------------------------------------------------------- theme and windows
if (-not (Test-Path -LiteralPath $DataDir)) { [void][IO.Directory]::CreateDirectory($DataDir) }
Ensure-Dir $TmpDir
Load-Settings
# one-time change of defaults: check for updates at start and keep no old installers
if ([string]$script:S.cfgRev -ne '1') {
    $script:S.autoCheck = $true
    $script:S.keepBackup = $false
    $script:S.cfgRev = '1'
    try { Save-Settings } catch { }
}

if ($script:S.lang -and $script:S.lang -ne 'en') {
    $lf = Join-Path (Join-Path $AppDir 'lang') ($script:S.lang + '.json')
    if (Test-Path -LiteralPath $lf) {
        try {
            $lo = (Read-Text $lf) | ConvertFrom-Json
            foreach ($p in $lo.PSObject.Properties) { if ($p.Value) { $script:L[$p.Name] = [string]$p.Value } }
        } catch { }
    }
}

if ($script:S.theme -eq 'light') {
    $script:Theme = @{ Bg = '#F5F5F4'; Panel = '#FFFFFF'; Card = '#FFFFFF'; Fg = '#1A1A1A'; Sub = '#666666'; Border = '#DADADA'; Accent = '#2563EB'; Sel = '#E8EEFB'; Hover = '#ECECEB'
        OkBg = '#E3F4EA'; OkFg = '#1E7A45'; NewBg = '#FBF0D9'; NewFg = '#8A5A00'; ErrBg = '#FBE4E4'; ErrFg = '#B03030'; NoneBg = '#ECECEC'; NoneFg = '#666666'; PcBg = '#E1EAFB'; PcFg = '#1D4FBF'
        CtaBg = '#1A1A1A'; CtaFg = '#FFFFFF'; OnAccent = '#FFFFFF'; Scroll = '#C4C4C4' }
} elseif ($script:S.theme -eq 'dark') {
    $script:Theme = @{ Bg = '#1E1E1E'; Panel = '#262626'; Card = '#2E2E2E'; Fg = '#F0F0F0'; Sub = '#A0A0A0'; Border = '#3E3E3E'; Accent = '#3B82F6'; Sel = '#2F3A50'; Hover = '#303030'
        OkBg = '#1F3B2C'; OkFg = '#7FD4A0'; NewBg = '#40341A'; NewFg = '#F0C36A'; ErrBg = '#452222'; ErrFg = '#F09090'; NoneBg = '#333333'; NoneFg = '#AAAAAA'; PcBg = '#22304D'; PcFg = '#8FB2F5'
        CtaBg = '#F0F0F0'; CtaFg = '#1A1A1A'; OnAccent = '#FFFFFF'; Scroll = '#555555' }
} else {
    $script:S.theme = 'slate'
    $script:Theme = @{ Bg = '#181D27'; Panel = '#141820'; Card = '#1C222E'; Fg = '#E2E8F0'; Sub = '#94A3B8'; Border = '#262E3D'; Accent = '#0EA5E9'; Sel = '#1E2D45'; Hover = '#222938'
        OkBg = '#12332B'; OkFg = '#6EE7B7'; NewBg = '#3A2E12'; NewFg = '#FCD34D'; ErrBg = '#3D1A22'; ErrFg = '#FDA4AF'; NoneBg = '#1E2633'; NoneFg = '#94A3B8'; PcBg = '#11344A'; PcFg = '#7DD3FC'
        CtaBg = '#0EA5E9'; CtaFg = '#FFFFFF'; OnAccent = '#FFFFFF'; Scroll = '#2C3545' }
}

# accent colours: light pair, dark pair, slate pair
$accents = @{
    blue   = @('#2563EB', '#E8EEFB', '#3B82F6', '#2F3A50', '#0EA5E9', '#1E2D45')
    green  = @('#1E8E5A', '#E3F4EA', '#34B27B', '#1F3B2C', '#34C98A', '#17352B')
    purple = @('#6D4BD8', '#EDE9FB', '#8B74E8', '#2E2A4D', '#9A86F0', '#2B2850')
    orange = @('#D8622A', '#FBEADF', '#EE7F45', '#46301F', '#F08A4B', '#3F2A1C')
}
$acc = $accents['blue']
if ($accents.ContainsKey([string]$script:S.accent)) { $acc = $accents[[string]$script:S.accent] }
$ai = 0
if ($script:S.theme -eq 'dark') { $ai = 2 } elseif ($script:S.theme -eq 'slate') { $ai = 4 }
$script:Theme.Accent = $acc[$ai]
$script:Theme.Sel = $acc[$ai + 1]
if ($script:S.theme -eq 'slate') { $script:Theme.CtaBg = $script:Theme.Accent }

function Mix-Color([string]$a, [string]$b, [double]$t) {
    $out = '#'
    foreach ($i in 1, 3, 5) {
        $x = [Convert]::ToInt32($a.Substring($i, 2), 16)
        $y = [Convert]::ToInt32($b.Substring($i, 2), 16)
        $out += ('{0:X2}' -f [int][math]::Round($x + ($y - $x) * $t))
    }
    return $out
}
if ($script:S.theme -eq 'light') {
    $script:Theme.CardHi = $script:Theme.Card
    $script:Theme.BgHi = $script:Theme.Bg
    $script:Theme.CtaBg2 = $script:Theme.CtaBg
    $script:Theme.GlowOp = '0'
} else {
    $script:Theme.CardHi = (Mix-Color $script:Theme.Card $script:Theme.Accent 0.16)
    $script:Theme.BgHi = (Mix-Color $script:Theme.Bg $script:Theme.Accent 0.09)
    $script:Theme.CtaBg2 = (Mix-Color $script:Theme.CtaBg '#FFFFFF' 0.30)
    if ($script:S.theme -eq 'slate') {
        if ([string]$script:S.accent -eq 'blue' -or -not $accents.ContainsKey([string]$script:S.accent)) { $script:Theme.CtaBg2 = '#2563EB' }
        else { $script:Theme.CtaBg2 = (Mix-Color $script:Theme.CtaBg '#000000' 0.25) }
    }
    $script:Theme.GlowOp = '0.45'
}
# pill borders and summary-card icon colours
foreach ($k in 'Ok', 'New', 'Err', 'None', 'Pc') { $script:Theme[$k + 'Bd'] = (Mix-Color ([string]$script:Theme[$k + 'Bg']) ([string]$script:Theme[$k + 'Fg']) 0.35) }
$kp = @{ K1 = '#0EA5E9'; K2 = '#F59E0B'; K3 = '#818CF8'; K4 = '#22D3EE' }
foreach ($k in $kp.Keys) {
    $script:Theme[$k + 'Fg'] = $kp[$k]
    $script:Theme[$k + 'Bg'] = (Mix-Color ([string]$script:Theme.Card) ([string]$kp[$k]) 0.14)
    $script:Theme[$k + 'Bd'] = (Mix-Color ([string]$script:Theme.Card) ([string]$kp[$k]) 0.32)
}

# Dark window title bar for the dark themes (Windows 10 2004 and later).
$script:DarkTitle = $false
if ($script:S.theme -ne 'light') {
    try {
        Add-Type -Name UaiDwm -Namespace Uai -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);'
        $script:DarkTitle = $true
    } catch { $script:DarkTitle = $false }
}

$script:CommonRes = @'
<Style TargetType="Button">
  <Setter Property="Background" Value="@Card@"/>
  <Setter Property="Foreground" Value="@Fg@"/>
  <Setter Property="BorderBrush" Value="@Border@"/>
  <Setter Property="BorderThickness" Value="1"/>
  <Setter Property="Padding" Value="13,6"/>
  <Setter Property="MinHeight" Value="32"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="Button">
        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7" Padding="{TemplateBinding Padding}">
          <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Opacity" Value="0.75"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter TargetName="bd" Property="Opacity" Value="0.45"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
<Style x:Key="Primary" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
  <Setter Property="Background" Value="@Accent@"/>
  <Setter Property="Foreground" Value="@OnAccent@"/>
  <Setter Property="BorderBrush" Value="@Accent@"/>
</Style>
<Style x:Key="Strong" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
  <Setter Property="Background">
    <Setter.Value>
      <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
        <GradientStop Color="@CtaBg@" Offset="0"/>
        <GradientStop Color="@CtaBg2@" Offset="1"/>
      </LinearGradientBrush>
    </Setter.Value>
  </Setter>
  <Setter Property="Foreground" Value="@CtaFg@"/>
  <Setter Property="BorderBrush" Value="@CtaBg@"/>
  <Setter Property="FontWeight" Value="SemiBold"/>
  <Setter Property="Effect">
    <Setter.Value>
      <DropShadowEffect Color="@Accent@" BlurRadius="18" ShadowDepth="0" Opacity="@GlowOp@"/>
    </Setter.Value>
  </Setter>
</Style>
<Style x:Key="Nav" TargetType="ListBoxItem">
  <Setter Property="Foreground" Value="@Fg@"/>
  <Setter Property="FontSize" Value="14"/>
  <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="ListBoxItem">
        <Border x:Name="bd" Background="Transparent" BorderBrush="Transparent" BorderThickness="1" CornerRadius="8" Margin="8,1">
          <Grid>
            <Border x:Name="ind" Width="3" CornerRadius="2" HorizontalAlignment="Left" Margin="-1,8,0,8" Background="@Accent@" Visibility="Collapsed"/>
            <ContentPresenter Margin="12,6,9,6"/>
          </Grid>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Background" Value="@Hover@"/></Trigger>
          <Trigger Property="IsSelected" Value="True">
            <Setter TargetName="bd" Property="Background" Value="@Sel@"/>
            <Setter TargetName="bd" Property="BorderBrush" Value="@K1Bd@"/>
            <Setter TargetName="ind" Property="Visibility" Value="Visible"/>
            <Setter Property="Foreground" Value="@Accent@"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
<Style x:Key="Link" TargetType="Button">
  <Setter Property="Foreground" Value="@Accent@"/>
  <Setter Property="Cursor" Value="Hand"/>
  <Setter Property="FontSize" Value="12"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="Button">
        <Border x:Name="bd" Background="Transparent" Padding="4,0">
          <ContentPresenter VerticalAlignment="Center"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="bd" Property="Opacity" Value="0.75"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter TargetName="bd" Property="Opacity" Value="0.4"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
<Style TargetType="ComboBox">
  <Setter Property="Foreground" Value="@Fg@"/>
  <Setter Property="MinHeight" Value="28"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="ComboBox">
        <Grid>
          <ToggleButton x:Name="tb" Focusable="False" ClickMode="Press" IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
            <ToggleButton.Template>
              <ControlTemplate TargetType="ToggleButton">
                <Border Background="@Card@" BorderBrush="@Border@" BorderThickness="1" CornerRadius="3">
                  <Path HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,10,0" Data="M0,0 L4,4 L8,0" Stroke="@Sub@" StrokeThickness="1.5"/>
                </Border>
              </ControlTemplate>
            </ToggleButton.Template>
          </ToggleButton>
          <ContentPresenter x:Name="cp" IsHitTestVisible="False" Content="{TemplateBinding SelectionBoxItem}" ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}" Margin="9,3,28,3" VerticalAlignment="Center" HorizontalAlignment="Left"/>
          <TextBox x:Name="PART_EditableTextBox" Visibility="Hidden" Margin="3,2,26,2" BorderThickness="0" Background="Transparent" Foreground="@Fg@" VerticalContentAlignment="Center"/>
          <Popup x:Name="PART_Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}" AllowsTransparency="True" Focusable="False" PopupAnimation="Fade">
            <Border MinWidth="{TemplateBinding ActualWidth}" MaxHeight="{TemplateBinding MaxDropDownHeight}" Background="@Card@" BorderBrush="@Border@" BorderThickness="1" CornerRadius="3" Margin="0,2,0,0">
              <ScrollViewer VerticalScrollBarVisibility="Auto">
                <StackPanel IsItemsHost="True"/>
              </ScrollViewer>
            </Border>
          </Popup>
        </Grid>
        <ControlTemplate.Triggers>
          <Trigger Property="IsEditable" Value="True">
            <Setter TargetName="PART_EditableTextBox" Property="Visibility" Value="Visible"/>
            <Setter TargetName="cp" Property="Visibility" Value="Hidden"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
<Style TargetType="ComboBoxItem">
  <Setter Property="Foreground" Value="@Fg@"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="ComboBoxItem">
        <Border x:Name="bd" Padding="9,5" Background="Transparent">
          <ContentPresenter/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsHighlighted" Value="True"><Setter TargetName="bd" Property="Background" Value="@Sel@"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
<Style TargetType="ScrollBar">
  <Setter Property="Background" Value="Transparent"/>
  <Setter Property="Width" Value="11"/>
  <Setter Property="MinWidth" Value="11"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="ScrollBar">
        <Grid Background="Transparent">
          <Track x:Name="PART_Track" IsDirectionReversed="True">
            <Track.Thumb>
              <Thumb>
                <Thumb.Template>
                  <ControlTemplate TargetType="Thumb"><Border CornerRadius="4" Background="@Scroll@" Margin="3,2"/></ControlTemplate>
                </Thumb.Template>
              </Thumb>
            </Track.Thumb>
          </Track>
        </Grid>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
  <Style.Triggers>
    <Trigger Property="Orientation" Value="Horizontal">
      <Setter Property="Width" Value="Auto"/>
      <Setter Property="MinWidth" Value="0"/>
      <Setter Property="Height" Value="11"/>
      <Setter Property="MinHeight" Value="11"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Grid Background="Transparent">
              <Track x:Name="PART_Track">
                <Track.Thumb>
                  <Thumb>
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb"><Border CornerRadius="4" Background="@Scroll@" Margin="2,3"/></ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Trigger>
  </Style.Triggers>
</Style>
<Style TargetType="TextBox">
  <Setter Property="Background" Value="@Card@"/>
  <Setter Property="Foreground" Value="@Fg@"/>
  <Setter Property="BorderBrush" Value="@Border@"/>
  <Setter Property="CaretBrush" Value="@Fg@"/>
  <Setter Property="Padding" Value="7,4"/>
  <Setter Property="MinHeight" Value="32"/>
  <Setter Property="BorderThickness" Value="1"/>
  <Setter Property="VerticalContentAlignment" Value="Center"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="TextBox">
        <Border x:Name="tb" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7">
          <ScrollViewer x:Name="PART_ContentHost" Focusable="False" Margin="{TemplateBinding Padding}"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="tb" Property="BorderBrush" Value="@Accent@"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter TargetName="tb" Property="Opacity" Value="0.55"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
<Style TargetType="CheckBox">
  <Setter Property="Foreground" Value="@Fg@"/>
  <Setter Property="Margin" Value="0,4"/>
  <Setter Property="Padding" Value="8,0,0,0"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="CheckBox">
        <StackPanel Orientation="Horizontal" Background="Transparent">
          <Border x:Name="box" Width="18" Height="18" CornerRadius="5" BorderThickness="1" BorderBrush="@Sub@" Background="@Panel@" VerticalAlignment="Center">
            <Path x:Name="mark" Data="M2.5,7 L5.5,10 L11,3.5" Stroke="#FFFFFF" StrokeThickness="2" Visibility="Collapsed"/>
          </Border>
          <ContentPresenter Margin="{TemplateBinding Padding}" VerticalAlignment="Center"/>
        </StackPanel>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="box" Property="BorderBrush" Value="@Accent@"/></Trigger>
          <Trigger Property="IsChecked" Value="True">
            <Setter TargetName="box" Property="Background" Value="@Accent@"/>
            <Setter TargetName="box" Property="BorderBrush" Value="@Accent@"/>
            <Setter TargetName="mark" Property="Visibility" Value="Visible"/>
          </Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
<Style TargetType="DataGridRow">
  <Setter Property="Background" Value="@Panel@"/>
  <Style.Triggers>
    <Trigger Property="IsMouseOver" Value="True"><Setter Property="Background" Value="@Hover@"/></Trigger>
  </Style.Triggers>
</Style>
<Style TargetType="Label"><Setter Property="Foreground" Value="@Fg@"/></Style>
<Style TargetType="ListBox">
  <Setter Property="Background" Value="@Panel@"/>
  <Setter Property="Foreground" Value="@Fg@"/>
  <Setter Property="BorderBrush" Value="@Border@"/>
</Style>
<Style TargetType="ProgressBar">
  <Setter Property="Foreground" Value="@Accent@"/>
  <Setter Property="Background" Value="@Border@"/>
  <Setter Property="BorderThickness" Value="0"/>
</Style>
<Style TargetType="DataGrid">
  <Setter Property="Background" Value="@Panel@"/>
  <Setter Property="Foreground" Value="@Fg@"/>
  <Setter Property="BorderBrush" Value="@Border@"/>
  <Setter Property="RowBackground" Value="@Panel@"/>
  <Setter Property="HorizontalGridLinesBrush" Value="@Border@"/>
</Style>
<Style TargetType="DataGridColumnHeader">
  <Setter Property="Background" Value="@Bg@"/>
  <Setter Property="Foreground" Value="@Sub@"/>
  <Setter Property="Padding" Value="8,6"/>
  <Setter Property="BorderBrush" Value="@Border@"/>
  <Setter Property="BorderThickness" Value="0,0,0,1"/>
</Style>
<Style TargetType="DataGridCell">
  <Setter Property="Foreground" Value="@Fg@"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="DataGridCell">
        <Border Background="{TemplateBinding Background}" Padding="8,0">
          <ContentPresenter VerticalAlignment="Center"/>
        </Border>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
  <Style.Triggers>
    <Trigger Property="IsSelected" Value="True"><Setter Property="Background" Value="@Sel@"/></Trigger>
  </Style.Triggers>
</Style>
'@

function New-Win([string]$xaml, $owner) {
    $x = $xaml.Replace('@RES@', $script:CommonRes)
    foreach ($k in $script:Theme.Keys) { $x = $x.Replace('@' + $k + '@', $script:Theme[$k]) }
    $ev = [System.Text.RegularExpressions.MatchEvaluator] { param($m) [System.Security.SecurityElement]::Escape((T $m.Groups[1].Value)) }
    $x = [regex]::Replace($x, '\[\[(\w+)\]\]', $ev)
    $w = [Windows.Markup.XamlReader]::Parse($x)
    try {
        $ico = Join-Path $AppDir 'icon.ico'
        if (Test-Path -LiteralPath $ico) { $w.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object System.Uri($ico))) }
    } catch { }
    if ($owner) { $w.Owner = $owner }
    if ($script:DarkTitle) {
        $w.add_SourceInitialized({ param($src, $e)
            try {
                $h = (New-Object System.Windows.Interop.WindowInteropHelper($src)).Handle
                $v = 1
                [void][Uai.UaiDwm]::DwmSetWindowAttribute($h, 20, [ref]$v, 4)
            } catch { }
        })
    }
    return $w
}

function Fill-Combo($cmb, $pairs, $current) {
    $cmb.Items.Clear()
    foreach ($p in $pairs) {
        $i = New-Object System.Windows.Controls.ComboBoxItem
        $i.Content = [string]$p[1]; $i.Tag = [string]$p[0]
        [void]$cmb.Items.Add($i)
        if ([string]$p[0] -eq [string]$current) { $cmb.SelectedItem = $i }
    }
    if ($cmb.SelectedIndex -lt 0 -and $cmb.Items.Count -gt 0) { $cmb.SelectedIndex = 0 }
}

function Get-ComboValue($cmb) {
    if ($cmb.SelectedItem) { return [string]$cmb.SelectedItem.Tag }
    return ''
}

function Get-Categories {
    $c = @{}
    foreach ($a in $script:Apps) { if ($a.category) { $c[[string]$a.category] = 1 } }
    return @($c.Keys | Sort-Object)
}

function Show-Input([string]$label, [string]$default, $owner) {
    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="380" SizeToContent="Height" ResizeMode="NoResize" WindowStartupLocation="CenterOwner"
        Background="@Bg@" Foreground="@Fg@" FontSize="13" ShowInTaskbar="False">
  <Window.Resources>@RES@</Window.Resources>
  <StackPanel Margin="14">
    <TextBlock x:Name="lbl" Margin="0,0,0,6"/>
    <TextBox x:Name="txt"/>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0">
      <Button x:Name="btnCancel" Content="[[cancel]]" Margin="0,0,8,0" IsCancel="True"/>
      <Button x:Name="btnOk" Content="[[ok]]" Style="{StaticResource Primary}" IsDefault="True"/>
    </StackPanel>
  </StackPanel>
</Window>
'@
    $w = New-Win $xaml $owner
    $w.Title = $AppTitle
    $txt = $w.FindName('txt')
    $w.FindName('lbl').Text = $label
    $txt.Text = $default
    $res = @{ ok = $false; value = '' }
    $w.FindName('btnOk').add_Click({ $res.ok = $true; $res.value = $txt.Text.Trim(); $w.Close() })
    [void]$txt.Focus()
    [void]$w.ShowDialog()
    if ($res.ok) { return $res.value }
    return ''
}

# ---------------------------------------------------------------- main table
$script:Table = New-Object System.Data.DataTable
[void]$script:Table.Columns.Add('Sel', [bool])
foreach ($c in 'Id', 'Name', 'Category', 'Version', 'Installed', 'Status', 'Kind', 'Initial', 'Color', 'ColorFg', 'Size') { [void]$script:Table.Columns.Add($c, [string]) }
[void]$script:Table.Columns.Add('Bytes', [long])
[void]$script:Table.Columns.Add('Icon', [object])
[void]$script:Table.Columns.Add('HasIcon', [string])
[void]$script:Table.Columns.Add('Busy', [string])
foreach ($c in 'OnUsb', 'Upd', 'OnPc') { [void]$script:Table.Columns.Add($c, [string]) }
$script:QuickFilter = ''
$script:IconCache = @{}
$script:RowById = @{}
$script:SizeById = @{}
$script:Palette = @(
    @('#FAECE7', '#712B13'), @('#FAEEDA', '#633806'), @('#E6F1FB', '#0C447C'), @('#E1F5EE', '#085041'),
    @('#EEEDFE', '#3C3489'), @('#FBEAF0', '#72243E'), @('#EAF3DE', '#27500A'), @('#F1EFE8', '#444441')
)

function Find-InstalledIcon($app) {
    $pat = [string]$app.detect
    if (-not $pat) { $pat = '*' + $app.name + '*' }
    foreach ($i in $script:Installed) {
        if ($i.name -like $pat -and $i.icon) {
            $p = ([string]$i.icon).Trim().Trim('"')
            $p = ($p -replace ',\s*-?\d+$', '').Trim().Trim('"')
            if ($p) { return $p }
        }
    }
    return ''
}

function Convert-ToImage([string]$file) {
    $ext = [IO.Path]::GetExtension($file).ToLower()
    if ($ext -in @('.png', '.ico')) {
        $ms = New-Object System.IO.MemoryStream(, [IO.File]::ReadAllBytes($file))
        $dec = [System.Windows.Media.Imaging.BitmapDecoder]::Create($ms, [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
        $best = $null
        foreach ($f in $dec.Frames) { if ($null -eq $best -or $f.PixelWidth -gt $best.PixelWidth) { $best = $f } }
        if ($best) { $best.Freeze() }
        return $best
    }
    $ico = [System.Drawing.Icon]::ExtractAssociatedIcon($file)
    if (-not $ico) { return $null }
    $src = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($ico.Handle, [System.Windows.Int32Rect]::Empty, [System.Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions())
    $src.Freeze()
    $ico.Dispose()
    return $src
}

function Save-IconPng($src, [string]$path) {
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($src))
    $fs = [IO.File]::Create($path)
    try { $enc.Save($fs) } finally { $fs.Close() }
}

# Pulls the first icon out of an .msi installer and returns the path of a temporary file, or ''.
function Get-MsiIconFile([string]$msi) {
    $out = ''
    $inst = New-Object -ComObject WindowsInstaller.Installer
    $db = $inst.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $inst, @($msi, 0))
    $view = $db.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $db, @('SELECT `Name`,`Data` FROM `Icon`'))
    [void]$view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)
    for ($n = 0; $n -lt 40; $n++) {
        $rec = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)
        if ($null -eq $rec) { break }
        $size = [int]$rec.GetType().InvokeMember('DataSize', 'GetProperty', $null, $rec, @(2))
        if ($size -lt 64) { continue }
        $str = [string]$rec.GetType().InvokeMember('ReadStream', 'InvokeMethod', $null, $rec, @(2, $size, 1))
        $bytes = [Text.Encoding]::GetEncoding(28591).GetBytes($str)
        $ext = ''
        if ($bytes.Length -gt 4 -and $bytes[0] -eq 0 -and $bytes[1] -eq 0 -and $bytes[2] -eq 1 -and $bytes[3] -eq 0) { $ext = '.ico' }
        elseif ($bytes.Length -gt 2 -and $bytes[0] -eq 0x4D -and $bytes[1] -eq 0x5A) { $ext = '.exe' }
        if (-not $ext) { continue }
        $out = Join-Path $TmpDir ('msiicon-' + [guid]::NewGuid().ToString('N') + $ext)
        [IO.File]::WriteAllBytes($out, $bytes)
        break
    }
    try { [void]$view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null) } catch { }
    foreach ($o in $view, $db, $inst) { try { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($o) } catch { } }
    return $out
}

# Icon for an app: saved copy on the stick, else from its installer, else from the program installed on this PC.
function Get-AppIcon($app) {
    $id = [string]$app.id
    if ($script:IconCache.ContainsKey($id)) { return $script:IconCache[$id] }
    $src = $null
    $dir = Join-Path $DataDir 'icons'
    $png = Join-Path $dir ($id + '.png')
    try {
        if (Test-Path -LiteralPath $png) {
            $src = Convert-ToImage $png
        } else {
            if (Test-AppFile $app) {
                $path = Get-AppFile $app
                $ext = [IO.Path]::GetExtension($path).ToLower()
                if ($ext -eq '.exe') {
                    try { $src = Convert-ToImage $path } catch { $src = $null }
                } elseif ($ext -eq '.msi') {
                    try {
                        $f = Get-MsiIconFile $path
                        if ($f) {
                            $src = Convert-ToImage $f
                            Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue
                        }
                    } catch { $src = $null }
                }
            }
            if (-not $src) {
                try {
                    $ip = Find-InstalledIcon $app
                    if ($ip -and (Test-Path -LiteralPath $ip)) { $src = Convert-ToImage $ip }
                } catch { $src = $null }
            }
            if ($src) {
                try { Ensure-Dir $dir; Save-IconPng $src $png } catch { }
            }
        }
    } catch { $src = $null }
    if (-not $src) {
        # Last resort: the small web icon of the publisher's site, fetched during Check.
        try {
            $web = Join-Path $dir ($id + '.web.png')
            if (Test-Path -LiteralPath $web) { $src = Convert-ToImage $web }
        } catch { $src = $null }
    }
    $script:IconCache[$id] = $src
    return $src
}

# Fetches a small web icon for every app that has no icon yet, in the background, without blocking the window.
$script:IconProc = $null
function Start-IconFetch {
    try {
        if ($script:IconProc -or $script:JobRunning) { return }
        if (-not (Test-Net)) { return }
        $dir = Join-Path $DataDir 'icons'
        Ensure-Dir $dir
        $lines = @()
        foreach ($a in $script:Apps) {
            if (-not $a.homepage) { continue }
            $id = [string]$a.id
            if ((Test-Path -LiteralPath (Join-Path $dir ($id + '.png'))) -or (Test-Path -LiteralPath (Join-Path $dir ($id + '.web.png')))) { continue }
            $hn = ''
            try { $hn = ([Uri]$a.homepage).Host } catch { $hn = '' }
            if ($hn -notmatch '^[A-Za-z0-9\.\-]+$') { continue }
            $lines += ($hn + '|' + (Join-Path $dir ($id + '.web.png')))
        }
        if ($lines.Count -eq 0) { return }
        $listFile = Join-Path $TmpDir 'iconjobs.txt'
        $scriptFile = Join-Path $TmpDir 'iconfetch.ps1'
        [IO.File]::WriteAllLines($listFile, [string[]]$lines)
        $code = @'
param([string]$List)
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$wc = New-Object Net.WebClient
foreach ($line in [IO.File]::ReadAllLines($List)) {
    $p = $line.Split('|')
    if ($p.Length -ne 2) { continue }
    try {
        $tmp = $p[1] + '.part'
        $wc.DownloadFile('https://www.google.com/s2/favicons?sz=64&domain=' + $p[0], $tmp)
        if ((Get-Item -LiteralPath $tmp).Length -gt 100) { Move-Item -LiteralPath $tmp -Destination $p[1] -Force } else { Remove-Item -LiteralPath $tmp -Force }
    } catch { }
}
'@
        [IO.File]::WriteAllText($scriptFile, $code)
        Write-Log ("Fetching web icons for $($lines.Count) apps in the background")
        $script:IconProc = Start-Proc 'powershell.exe' ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -List "{1}"' -f $scriptFile, $listFile) $true $null
    } catch { Write-Log ('Icon fetch could not start: ' + $_.Exception.Message); $script:IconProc = $null }
}

function Complete-IconFetch {
    if (-not $script:IconProc) { return }
    if (-not $script:IconProc.HasExited) { return }
    $script:IconProc = $null
    if ($script:JobRunning) { return }
    foreach ($k in @($script:IconCache.Keys)) { if ($null -eq $script:IconCache[$k]) { $script:IconCache.Remove($k) } }
    foreach ($a in $script:Apps) { Update-Row $a }
    Update-Inspector
    Write-Log 'Web icons fetched'
}

function Get-AppStatus($app) {
    $id = [string]$app.id
    if ($script:Override.ContainsKey($id)) { return $script:Override[$id] }
    if (-not (Test-AppFile $app)) {
        if ($app.file) { return @{ Kind = 'err'; Text = (T 'st_nofile') } }
        return @{ Kind = 'none'; Text = (T 'st_none') }
    }
    if ($app.shaOk -eq 'no') { return @{ Kind = 'err'; Text = (T 'st_hashbad') } }
    if ($app.latest -and $app.latest -ne $app.version) { return @{ Kind = 'new'; Text = ((T 'st_new') -f $app.latest) } }
    if (Test-PcOlder $app) { return @{ Kind = 'pc'; Text = ((T 'st_pc_short') -f (Find-Installed $app)) } }
    return @{ Kind = 'ok'; Text = (T 'st_ready') }
}

function Update-Row($app) {
    $id = [string]$app.id
    if (-not $script:RowById.ContainsKey($id)) { return }
    $r = $script:RowById[$id]
    $st = Get-AppStatus $app
    $inst = Find-Installed $app
    if ($inst -eq 'yes') { $inst = [char]0x2713 }
    $ver = [string]$app.version
    if (-not (Test-AppFile $app)) { $ver = '' }
    $r['Name'] = [string]$app.name
    $nm = ([string]$app.name).Trim()
    $sum = 0
    foreach ($ch in $nm.ToCharArray()) { $sum += [int]$ch }
    $pal = $script:Palette[$sum % $script:Palette.Count]
    if ($nm) { $r['Initial'] = $nm.Substring(0, 1).ToUpper() } else { $r['Initial'] = '?' }
    $r['Color'] = $pal[0]
    $r['ColorFg'] = $pal[1]
    $r['Category'] = [string]$app.category
    $r['Version'] = $ver
    $r['Installed'] = [string]$inst
    $r['Status'] = [string]$st.Text
    $bytes = [long]0
    if (Test-AppFile $app) { try { $bytes = [long](Get-Item -LiteralPath (Get-AppFile $app)).Length } catch { } }
    $script:SizeById[$id] = $bytes
    $hasFile = ($bytes -gt 0) -or (Test-AppFile $app)
    if ($hasFile) { $r['OnUsb'] = 'y' } else { $r['OnUsb'] = '' }
    if (Find-Installed $app) { $r['OnPc'] = 'y' } else { $r['OnPc'] = '' }
    if ($hasFile -and (($app.latest -and $app.latest -ne $app.version) -or (Test-PcOlder $app))) { $r['Upd'] = 'y' } else { $r['Upd'] = '' }
    $ic = $null
    try { $ic = Get-AppIcon $app } catch { $ic = $null }
    if ($ic) { $r['Icon'] = $ic; $r['HasIcon'] = 'y' } else { $r['Icon'] = [DBNull]::Value; $r['HasIcon'] = '' }
    if ($script:Override.ContainsKey($id) -and $script:Override[$id].Busy) { $r['Busy'] = 'y' } else { $r['Busy'] = '' }
    $r['Bytes'] = $bytes
    if ($bytes -gt 0) { $r['Size'] = (Format-Size ([double]$bytes)) } else { $r['Size'] = '' }
    $r['Kind'] = [string]$st.Kind
}

function Set-Override($app, [string]$kind, [string]$text) {
    $busy = ($text -eq (T 'st_verifying')) -or ($text -eq (T 'st_installing')) -or ($text -eq (T 'st_downloading')) -or ($text -eq (T 'st_checking')) -or ($text -eq (T 'st_post'))
    $script:Override[[string]$app.id] = @{ Kind = $kind; Text = $text; Busy = $busy }
    Update-Row $app
}

function Set-QuickFilter([string]$f) {
    if ($script:QuickFilter -eq $f) { $script:QuickFilter = '' } else { $script:QuickFilter = $f }
    $bc = New-Object System.Windows.Media.BrushConverter
    foreach ($p in @(@('usb', $script:cardUsb), @('upd', $script:cardUpd), @('pc', $script:cardPc))) {
        if ($script:QuickFilter -eq $p[0]) {
            $p[1].BorderBrush = $bc.ConvertFromString($script:Theme.Accent)
            if ($script:S.theme -ne 'light') {
                $fx = New-Object System.Windows.Media.Effects.DropShadowEffect
                $fx.Color = [System.Windows.Media.ColorConverter]::ConvertFromString($script:Theme.Accent)
                $fx.BlurRadius = 16; $fx.ShadowDepth = 0; $fx.Opacity = 0.55
                $p[1].Effect = $fx
            }
        } else {
            $p[1].BorderBrush = $bc.ConvertFromString($script:Theme.Border)
            $p[1].Effect = $null
        }
    }
    if ($script:QuickFilter) {
        $script:txtFilter.Text = (T ('flt_' + $script:QuickFilter))
        $script:filterBar.Visibility = 'Visible'
    } else { $script:filterBar.Visibility = 'Collapsed' }
    Update-UpdateButtons
    Update-Filter
}

function Get-UpdateLists {
    $dl = @(); $inst = @()
    foreach ($a in $script:Apps) {
        if (-not (Test-AppFile $a)) { continue }
        if ($a.latest -and [string]$a.latest -ne [string]$a.version) { $dl += $a }
        elseif (Test-PcOlder $a) { $inst += $a }
    }
    return @{ dl = $dl; inst = $inst }
}

function Update-UpdateButtons {
    try {
        if ($script:QuickFilter -ne 'upd') { $script:btnUpdDl.Visibility = 'Collapsed'; $script:btnUpdInst.Visibility = 'Collapsed'; return }
        $l = Get-UpdateLists
        $script:btnUpdDl.Content = ((T 'upd_dl_all') -f $l.dl.Count)
        $script:btnUpdInst.Content = ((T 'upd_inst_all') -f $l.inst.Count)
        $script:btnUpdDl.Visibility = 'Visible'; $script:btnUpdInst.Visibility = 'Visible'
        $script:btnUpdDl.IsEnabled = ($l.dl.Count -gt 0) -and -not $script:JobRunning
        $script:btnUpdInst.IsEnabled = ($l.inst.Count -gt 0) -and -not $script:JobRunning
    } catch { }
}

function Rebuild-Table {
    $sel = @{}
    foreach ($r in $script:Table.Rows) { if ($r['Sel'] -eq $true) { $sel[[string]$r['Id']] = 1 } }
    $script:Table.Rows.Clear(); $script:RowById = @{}
    foreach ($a in @($script:Apps.ToArray() | Sort-Object { [string]$_.name })) {
        $r = $script:Table.NewRow()
        $r['Sel'] = $sel.ContainsKey([string]$a.id)
        $r['Id'] = [string]$a.id
        $script:Table.Rows.Add($r)
        $script:RowById[[string]$a.id] = $r
        Update-Row $a
    }
}

function Get-SelectedIds {
    $ids = @()
    foreach ($r in $script:Table.Rows) { if ($r['Sel'] -eq $true) { $ids += [string]$r['Id'] } }
    return $ids
}

function Update-Filter {
    try { [void]$script:grid.CommitEdit('Row', $true) } catch { }
    $parts = @()
    $q = $script:txtSearch.Text.Trim()
    if ($q) {
        $q = [regex]::Replace($q, '([\[\]\*%])', '[$1]').Replace("'", "''")
        $parts += "(Name LIKE '%$q%' OR Category LIKE '%$q%')"
    }
    if ($script:lstCats.SelectedIndex -gt 0) {
        $c = ([string]$script:lstCats.SelectedItem.Tag).Replace("'", "''")
        $parts += "Category = '$c'"
    }
    if ($script:QuickFilter -eq 'usb') { $parts += "OnUsb = 'y'" }
    elseif ($script:QuickFilter -eq 'upd') { $parts += "Upd = 'y'" }
    elseif ($script:QuickFilter -eq 'pc') { $parts += "OnPc = 'y'" }
    $script:Table.DefaultView.RowFilter = ($parts -join ' AND ')
}

function Get-NavKind([string]$name) {
    $n = $name.ToLower()
    if ($n -match 'antivir|virus') { return 'security' }
    if ($n -match 'brows|parl') { return 'browsers' }
    if ($n -match 'commun|chat|sazi') { return 'communication' }
    if ($n -match 'creat|design|rado') { return 'creative' }
    if ($n -match 'dev|izstr') { return 'development' }
    if ($n -match 'diag') { return 'diagnostics' }
    if ($n -match 'driv|draiv') { return 'drivers' }
    if ($n -match 'game|spel') { return 'games' }
    if ($n -match 'video|vms') { return 'video' }
    if ($n -match 'media|audio|multi') { return 'media' }
    if ($n -match 'office|biroj|doc') { return 'office' }
    if ($n -match 'secur|dros') { return 'security' }
    if ($n -match 'util|tool|riki|runtime') { return 'utilities' }
    return 'other'
}

function Get-NavGlyph([string]$name) {
    $map = @{ browsers = 0xE774; communication = 0xE8BD; creative = 0xE790; development = 0xE943; diagnostics = 0xE9D9; drivers = 0xE950
        games = 0xE7FC; video = 0xE714; media = 0xE768; office = 0xE8A5; security = 0xE72E; utilities = 0xE90F; other = 0xE7B8 }
    return [string][char]$map[(Get-NavKind $name)]
}

function Get-NavColor([string]$name) {
    $map = @{ browsers = '#60A5FA'; communication = '#818CF8'; creative = '#F472B6'; development = '#34D399'; diagnostics = '#2DD4BF'; drivers = '#A3E635'
        games = '#A78BFA'; video = '#F87171'; media = '#FB7185'; office = '#FBBF24'; security = '#F59E0B'; utilities = '#94A3B8'; other = '#94A3B8' }
    return $map[(Get-NavKind $name)]
}

function New-NavItem([string]$text, [string]$count, [string]$tag, [string]$glyph, [string]$color, [string]$pic = '') {
    $bc = New-Object System.Windows.Media.BrushConverter
    $i = New-Object System.Windows.Controls.ListBoxItem
    $dp = New-Object System.Windows.Controls.DockPanel
    if ($count) {
        $c = New-Object System.Windows.Controls.TextBlock
        $c.Text = $count; $c.FontSize = 11.5; $c.Opacity = 0.85
        $cb = New-Object System.Windows.Controls.Border
        $cb.CornerRadius = New-Object System.Windows.CornerRadius(5)
        $cb.Padding = '6,1'; $cb.Margin = '8,0,0,0'; $cb.VerticalAlignment = 'Center'
        try { $cb.Background = $bc.ConvertFromString($script:Theme.Hover) } catch { }
        $cb.Child = $c
        [System.Windows.Controls.DockPanel]::SetDock($cb, 'Right')
        [void]$dp.Children.Add($cb)
    }
    $picDone = $false
    if ($pic) {
        try {
            $pf = Join-Path (Join-Path $AppDir 'nav') ($pic + '.png')
            if (Test-Path -LiteralPath $pf) {
                $bi = New-Object System.Windows.Media.Imaging.BitmapImage
                $bi.BeginInit(); $bi.CacheOption = 'OnLoad'; $bi.UriSource = (New-Object System.Uri($pf)); $bi.EndInit(); $bi.Freeze()
                $im = New-Object System.Windows.Controls.Image
                $im.Source = $bi; $im.Width = 20; $im.Height = 20; $im.Margin = '0,0,10,0'; $im.VerticalAlignment = 'Center'
                [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($im, 'HighQuality')
                [System.Windows.Controls.DockPanel]::SetDock($im, 'Left')
                [void]$dp.Children.Add($im)
                $picDone = $true
            }
        } catch { $picDone = $false }
    }
    if ($glyph -and -not $picDone) {
        $g = New-Object System.Windows.Controls.TextBlock
        $g.Text = $glyph; $g.FontFamily = 'Segoe MDL2 Assets'; $g.FontSize = 14; $g.Width = 24; $g.VerticalAlignment = 'Center'
        if ($color) { try { $g.Foreground = $bc.ConvertFromString($color) } catch { } }
        [System.Windows.Controls.DockPanel]::SetDock($g, 'Left')
        [void]$dp.Children.Add($g)
    }
    $t = New-Object System.Windows.Controls.TextBlock
    $t.Text = $text; $t.TextTrimming = 'CharacterEllipsis'; $t.VerticalAlignment = 'Center'
    [void]$dp.Children.Add($t)
    $i.Content = $dp
    $i.Tag = $tag
    return $i
}

function Remove-Set([string]$name) {
    if (-not $name) { return }
    $r = [System.Windows.MessageBox]::Show(((T 'set_delete_q') -f $name), $AppTitle, 'YesNo', 'Question')
    if ([string]$r -ne 'Yes') { return }
    $keep = New-Object System.Collections.ArrayList
    foreach ($s in $script:Sets) { if ([string]$s.name -ne $name) { [void]$keep.Add($s) } }
    $script:Sets = $keep
    Save-Sets
    Rebuild-Lists
}

$script:SysBuilt = $false
function Hide-SysView {
    try {
        $script:sysHost.Visibility = 'Collapsed'
        $script:actionBar.Visibility = 'Visible'
    } catch { }
}

function Show-SysView {
    try {
        if (-not $script:SysBuilt) {
            Show-Drivers $script:Win $true | Out-Null
            $c = $script:drvWin.Content; $script:drvWin.Content = $null
            $script:sysDrv.Content = $c
            Show-Tweaks $script:Win $true | Out-Null
            $c = $script:twWin.Content; $script:twWin.Content = $null
            $script:sysTw.Content = $c
            $script:SysBuilt = $true
        } else {
            try { & $script:twRefresh } catch { }
        }
        $script:sysDrvTitle.Text = ((T 'sys_drivers') -f $script:drvTbl.DefaultView.Count)
        $script:sysTwTitle.Text = ((T 'sys_tweaks') -f $script:twTbl.Rows.Count)
        $script:sysHost.Visibility = 'Visible'
        $script:actionBar.Visibility = 'Collapsed'
    } catch {
        Write-Log ('Drivers and tweaks view failed: ' + $_.Exception.Message)
        Hide-SysView
        Msg $_.Exception.Message 'Warning'
    }
}

function Toggle-SysView {
    if ([string]$script:sysHost.Visibility -eq 'Visible') { Hide-SysView } else { Show-SysView }
}

function Rebuild-Lists {
    $cur = ''
    if ($script:lstCats.SelectedIndex -gt 0 -and $script:lstCats.SelectedItem) { $cur = [string]$script:lstCats.SelectedItem.Tag }
    $script:lstCats.Items.Clear()
    [void]$script:lstCats.Items.Add((New-NavItem (T 'all_apps') ([string]$script:Apps.Count) '' ([string][char]0xE71D) '#38BDF8' 'all'))
    $pick = 0; $ix = 0
    foreach ($c in (Get-Categories)) {
        $ix++
        $n = 0
        foreach ($a in $script:Apps) { if ($a.category -eq $c) { $n++ } }
        [void]$script:lstCats.Items.Add((New-NavItem $c ([string]$n) $c (Get-NavGlyph $c) (Get-NavColor $c) (Get-NavKind $c)))
        if ($cur -and $c -eq $cur) { $pick = $ix }
    }
    $script:lstCats.SelectedIndex = $pick
    $script:lstSets.Items.Clear()
    foreach ($s in $script:Sets) {
        $it = New-NavItem ([string]$s.name) ([string]@($s.ids).Count) ([string]$s.name) ([string][char]0xE8A4) '#38BDF8' 'set'
        try {
            $cm = New-Object System.Windows.Controls.ContextMenu
            $mi = New-Object System.Windows.Controls.MenuItem
            $mi.Header = (T 'set_delete')
            $mi.Tag = [string]$s.name
            $mi.add_Click({ param($src, $e) Remove-Set ([string]$src.Tag) })
            [void]$cm.Items.Add($mi)
            $it.ContextMenu = $cm
        } catch { }
        [void]$script:lstSets.Items.Add($it)
    }
    if ($script:Sets.Count -gt 0) { $script:txtSetsEmpty.Visibility = 'Collapsed' } else { $script:txtSetsEmpty.Visibility = 'Visible' }
}

function Update-StatusBar {
    $repo = Get-RepoDir
    $size = 0
    try {
        if (Test-Path -LiteralPath $repo) {
            $m = Get-ChildItem -LiteralPath $repo -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum
            if ($m -and $m.Sum) { $size = [double]$m.Sum }
        }
    } catch { }
    $script:txtRepo.Text = $repo
    $onUsb = 0; $upd = 0; $onPc = 0
    foreach ($a in $script:Apps) {
        $has = Test-AppFile $a
        if ($has) { $onUsb++ }
        if (Find-Installed $a) { $onPc++ }
        if ($has -and (($a.latest -and $a.latest -ne $a.version) -or (Test-PcOlder $a))) { $upd++ }
    }
    $script:stUsb.Text = ((T 'stat_of') -f $onUsb, $script:Apps.Count)
    $script:stUpd.Text = [string]$upd
    if ($upd -gt 0) { $script:badgeUpdText.Text = [string]$upd; $script:badgeUpd.Visibility = 'Visible' } else { $script:badgeUpd.Visibility = 'Collapsed' }
    $script:stPc.Text = [string]$onPc
    $script:stRepo.Text = (Format-Size $size)
    try {
        $di = New-Object IO.DriveInfo([IO.Path]::GetPathRoot($repo))
        $total = [double]$di.TotalSize; $freeB = [double]$di.AvailableFreeSpace
        $script:txtDisk.Text = ((T 'disk_info') -f $di.Name, (Format-Size $freeB), (Format-Size $total))
        if ($total -gt 0) { $script:barDisk.Value = [math]::Min(100, [math]::Max(0, 100 * ($total - $freeB) / $total)) }
    } catch { $script:txtDisk.Text = '' }
    $bcn = New-Object System.Windows.Media.BrushConverter
    if (Test-Net) {
        $script:txtNet.Text = (T 'net_yes')
        $script:dotNet.Fill = $bcn.ConvertFromString($script:Theme.OkFg)
        if ($script:S.theme -ne 'light') {
            $fx = New-Object System.Windows.Media.Effects.DropShadowEffect
            $fx.Color = [System.Windows.Media.ColorConverter]::ConvertFromString($script:Theme.OkFg)
            $fx.BlurRadius = 8; $fx.ShadowDepth = 0; $fx.Opacity = 0.9
            $script:dotNet.Effect = $fx
        }
    } else {
        $script:txtNet.Text = (T 'net_no')
        $script:dotNet.Fill = $bcn.ConvertFromString($script:Theme.NoneFg)
        $script:dotNet.Effect = $null
    }
}

function Update-InstallButton {
    $ids = @(Get-SelectedIds)
    $missing = 0
    foreach ($i in $ids) {
        $a = $script:AppById[$i]
        if ($a -and -not (Test-AppFile $a)) { $missing++ }
    }
    $script:InstallMissing = $missing
    $script:btnInstall.IsEnabled = (-not $script:JobRunning) -and ($ids.Count -gt 0) -and ($missing -eq 0)
}

function Update-SelText {
    Update-InstallButton
    if ($script:JobRunning) { return }
    $ids = @(Get-SelectedIds)
    $sum = [double]0
    foreach ($i in $ids) { if ($script:SizeById.ContainsKey($i)) { $sum += [double]$script:SizeById[$i] } }
    if ($script:InstallMissing -gt 0) { $script:txtStatus.Text = ((T 'sel_missing') -f $ids.Count, $script:InstallMissing) }
    elseif ($sum -gt 0) { $script:txtStatus.Text = ((T 'n_selected_size') -f $ids.Count, (Format-Size $sum)) }
    else { $script:txtStatus.Text = ((T 'n_selected') -f $ids.Count) }
}

$script:ShaCache = @{}
function Get-AppSha($app, [bool]$force) {
    if (-not (Test-AppFile $app)) { return '' }
    $f = Get-Item -LiteralPath (Get-AppFile $app)
    $key = ([string]$f.Length + '|' + [string]$f.LastWriteTimeUtc.Ticks)
    $ck = $f.FullName + '|' + $key
    if ($script:ShaCache.ContainsKey($ck)) { return $script:ShaCache[$ck] }
    if ($app.sha256 -and $app.shaKey -eq $key) { $script:ShaCache[$ck] = [string]$app.sha256; return [string]$app.sha256 }
    if (-not $force -and $f.Length -gt 60MB) { return '?' }
    $hash = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLower()
    $script:ShaCache[$ck] = $hash
    $app.sha256 = $hash
    $app.shaKey = $key
    $list = @(([string]$app.shaList) -split ',' | Where-Object { $_ })
    if ($list.Count -gt 0) { if ($list -contains $hash) { $app.shaOk = 'yes' } else { $app.shaOk = 'no' } }
    return $hash
}

function Update-Inspector {
    $a = $null
    $rv = $script:grid.SelectedItem
    if ($rv) { $a = $script:AppById[[string]$rv['Id']] }
    if (-not $a) {
        $script:insEmpty.Visibility = 'Visible'
        $script:insBody.Visibility = 'Collapsed'
        return
    }
    $script:insEmpty.Visibility = 'Collapsed'
    $script:insBody.Visibility = 'Visible'
    $dsc = Get-AppDesc $a
    $script:insDesc.Text = $dsc
    if ($dsc) { $script:insDesc.Visibility = 'Visible' } else { $script:insDesc.Visibility = 'Collapsed' }
    $script:insName.Text = [string]$a.name
    $ic = $null
    try { $ic = Get-AppIcon $a } catch { $ic = $null }
    if ($ic) { $script:insIcon.Source = $ic; $script:insIcon.Visibility = 'Visible' } else { $script:insIcon.Source = $null; $script:insIcon.Visibility = 'Collapsed' }
    $sub = [string]$a.category
    if ((Test-AppFile $a) -and $a.version) { $sub = ([string]$a.version + '  |  ' + [string]$a.category) }
    $script:insSub.Text = $sub
    $h = ''
    try { $h = Get-AppSha $a $false } catch { $h = '' }
    if (-not $h) { $script:insSha.Text = (T 'ins_none'); $script:insShaBtn.Visibility = 'Collapsed' }
    elseif ($h -eq '?') { $script:insSha.Text = (T 'sha_click'); $script:insShaBtn.Visibility = 'Visible' }
    else { $script:insSha.Text = $h; $script:insShaBtn.Visibility = 'Collapsed' }
    $bci = New-Object System.Windows.Media.BrushConverter
    if ($a.shaOk -eq 'yes') { $script:insShaState.Text = (T 'sha_ok'); $script:insShaState.Foreground = $bci.ConvertFromString($script:Theme.OkFg) }
    elseif ($a.shaOk -eq 'no') { $script:insShaState.Text = (T 'sha_bad'); $script:insShaState.Foreground = $bci.ConvertFromString($script:Theme.ErrFg) }
    elseif ($h -and $h -ne '?') { $script:insShaState.Text = (T 'sha_na'); $script:insShaState.Foreground = $bci.ConvertFromString($script:Theme.Sub) }
    else { $script:insShaState.Text = '' }
    $script:insInst.IsEnabled = (Test-AppFile $a) -and (-not $script:JobRunning) -and ($a.shaOk -ne 'no')
    $script:insDl.IsEnabled = (-not $script:JobRunning) -and (($a.source -eq 'winget') -or [bool]$a.url)
    $script:insCheck.IsEnabled = (-not $script:JobRunning) -and ($a.source -eq 'winget')
    if ($script:insSha.Text -match '^[0-9a-f]{64}$') { $script:insShaCopy.Visibility = 'Visible' } else { $script:insShaCopy.Visibility = 'Collapsed' }
    if (Test-AppFile $a) {
        $sz = ''
        if ($script:SizeById.ContainsKey([string]$a.id) -and $script:SizeById[[string]$a.id] -gt 0) { $sz = '  (' + (Format-Size ([double]$script:SizeById[[string]$a.id])) + ')' }
        $script:insUsb.Text = ([string]$a.version + $sz)
        $script:insFile.Text = [IO.Path]::GetFileName([string]$a.file)
    } else {
        $script:insUsb.Text = (T 'ins_not_dl')
        $script:insFile.Text = (T 'ins_none')
    }
    $inst = Find-Installed $a
    if (-not $inst) { $script:insPc.Text = (T 'ins_not_inst') } elseif ($inst -eq 'yes') { $script:insPc.Text = [string][char]0x2713 } else { $script:insPc.Text = $inst }
    if ($a.source -eq 'winget') {
        if ($a.latest) { $script:insLatest.Text = [string]$a.latest } else { $script:insLatest.Text = (T 'ins_unknown') }
        $script:insSource.Text = ('winget: ' + [string]$a.wingetId)
    } else {
        $script:insLatest.Text = (T 'ins_none')
        if ($a.url) { $script:insSource.Text = [string]$a.url } else { $script:insSource.Text = (T 'ins_custom') }
    }
    if ($a.silentArgs) { $script:insSilent.Text = [string]$a.silentArgs } else { $script:insSilent.Text = (T 'ins_none') }
    if ($a.detect) { $script:insDetect.Text = [string]$a.detect } else { $script:insDetect.Text = ('*' + [string]$a.name + '*') }
    if ($a.postCmd) { $script:insPost.Text = [string]$a.postCmd } else { $script:insPost.Text = (T 'ins_none') }
}

function Edit-Selected {
    $rv = $script:grid.SelectedItem
    if (-not $rv) { return }
    $a = $script:AppById[[string]$rv['Id']]
    if (-not $a) { return }
    if (Show-AppDialog $a $script:Win) { Refresh-All }
}

function Refresh-All {
    foreach ($k in @($script:IconCache.Keys)) { if ($null -eq $script:IconCache[$k]) { $script:IconCache.Remove($k) } }
    $script:Installed = @(Get-InstalledList)
    Rebuild-Table
    Rebuild-Lists
    Update-Filter
    Update-StatusBar
    Update-SelText
    Update-Inspector
}

# ---------------------------------------------------------------- job engine
$script:Queue = New-Object System.Collections.ArrayList
$script:Cur = $null
$script:JobRunning = $false
$script:JobMode = ''
$script:JobTotal = 0
$script:JobDone = 0
$script:StopRequested = $false
$script:Stats = @{ ok = 0; fail = 0; skip = 0; new = 0 }
$script:Results = New-Object System.Collections.ArrayList

$script:Prog = $null
function Open-Progress([string]$title) {
    $oldProg = $script:Prog
    $script:Prog = $null
    if ($oldProg) { try { $oldProg.win.Close() } catch { } }
    try {
        $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="560" Height="470" ResizeMode="NoResize" WindowStartupLocation="CenterOwner"
        Background="@Bg@" Foreground="@Fg@" FontSize="13" ShowInTaskbar="False">
  <Window.Resources>@RES@</Window.Resources>
  <DockPanel Margin="18,16">
    <DockPanel DockPanel.Dock="Top" Margin="0,0,0,12">
      <TextBlock x:Name="pPct" DockPanel.Dock="Right" FontFamily="Consolas" Foreground="@Accent@" VerticalAlignment="Center" Text="0%"/>
      <TextBlock x:Name="pTitle" FontSize="15" FontWeight="SemiBold"/>
    </DockPanel>
    <ProgressBar x:Name="pBar" DockPanel.Dock="Top" Height="8" Minimum="0" Maximum="100"/>
    <TextBlock x:Name="pCur" DockPanel.Dock="Top" Margin="0,12,0,8" TextTrimming="CharacterEllipsis" Text="[[prog_prep]]"/>
    <Border x:Name="pDlBox" DockPanel.Dock="Top" Visibility="Collapsed" Background="@Panel@" BorderBrush="@Border@" BorderThickness="1" CornerRadius="8" Padding="12,10" Margin="0,0,0,10">
      <StackPanel>
        <DockPanel Margin="0,0,0,6">
          <TextBlock x:Name="pDlPct" DockPanel.Dock="Right" FontFamily="Consolas" FontWeight="SemiBold" Foreground="@Accent@"/>
          <TextBlock x:Name="pDlName" TextTrimming="CharacterEllipsis" FontWeight="SemiBold"/>
        </DockPanel>
        <ProgressBar x:Name="pDl" Height="6" Minimum="0" Maximum="100"/>
        <TextBlock x:Name="pDlInfo" Margin="0,6,0,0" Foreground="@Sub@" FontFamily="Consolas" FontSize="12"/>
      </StackPanel>
    </Border>
    <StackPanel DockPanel.Dock="Bottom" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,12,0,0">
      <Button x:Name="pStop" Content="[[stop]]" Margin="0,0,8,0"/>
      <Button x:Name="pDone" Content="[[prog_done]]" Style="{StaticResource Primary}" IsEnabled="False" MinWidth="90"/>
    </StackPanel>
    <TextBox x:Name="pLog" IsReadOnly="True" FontFamily="Consolas" FontSize="12" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" VerticalContentAlignment="Top" AcceptsReturn="True" Background="@Panel@"/>
  </DockPanel>
</Window>
'@
        $w = New-Win $xaml $script:Win
        $w.Title = $title
        $w.FindName('pTitle').Text = $title
        $script:Prog = @{ win = $w; bar = $w.FindName('pBar'); pct = $w.FindName('pPct'); cur = $w.FindName('pCur'); log = $w.FindName('pLog'); done = $w.FindName('pDone'); stop = $w.FindName('pStop')
            dlBox = $w.FindName('pDlBox'); dl = $w.FindName('pDl'); dlPct = $w.FindName('pDlPct'); dlName = $w.FindName('pDlName'); dlInfo = $w.FindName('pDlInfo') }
        $script:Prog.done.add_Click({ if ($script:Prog) { $script:Prog.win.Close() } })
        $script:Prog.stop.add_Click({
            if ($script:JobRunning) {
                $script:StopRequested = $true
                $script:Prog.stop.IsEnabled = $false
                $script:txtStatus.Text = (T 'job_stopping')
                Write-Log 'Stop pressed'
            }
        })
        $w.add_Closing({ param($src, $e)
            if ($script:JobRunning -and $script:Prog -and [object]::ReferenceEquals($script:Prog.win, $src)) { $e.Cancel = $true }
        })
        $w.add_Closed({ param($src, $e)
            if ($script:Prog -and [object]::ReferenceEquals($script:Prog.win, $src)) { $script:Prog = $null }
        })
        $w.Show()
    } catch { Write-Log ('Progress window failed: ' + $_.Exception.Message); $script:Prog = $null }
}

function Add-ProgressLine([string]$text) {
    if (-not $script:Prog) { return }
    try { $script:Prog.log.AppendText($text + "`r`n"); $script:Prog.log.ScrollToEnd() } catch { }
}

# ---- live download progress (bar, percentage, size and speed)
function Read-TailText([string]$path, [int]$max = 4096) {
    try {
        if (-not $path -or -not (Test-Path -LiteralPath $path)) { return '' }
        $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
        try {
            $len = $fs.Length; $start = [math]::Max(0, $len - $max)
            [void]$fs.Seek($start, 'Begin')
            $buf = New-Object byte[] ($len - $start)
            [void]$fs.Read($buf, 0, $buf.Length)
            return [Text.Encoding]::UTF8.GetString($buf)
        } finally { $fs.Dispose() }
    } catch { return '' }
}

function ConvertTo-Bytes([string]$num, [string]$unit) {
    $v = 0.0
    [void][double]::TryParse(($num -replace ',', '.'), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$v)
    switch ($unit.ToUpper()) { 'KB' { $v *= 1KB } 'MB' { $v *= 1MB } 'GB' { $v *= 1GB } }
    return [double]$v
}

function Get-FolderBytes([string]$dir) {
    try {
        if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { return 0 }
        $s = 0.0
        foreach ($f in [IO.Directory]::GetFiles($dir, '*', 'AllDirectories')) { try { $s += (New-Object IO.FileInfo($f)).Length } catch { } }
        return $s
    } catch { return 0 }
}

function Hide-DownloadProgress {
    if ($script:Prog -and $script:Prog.dlBox) { try { $script:Prog.dlBox.Visibility = 'Collapsed' } catch { } }
}

function Update-DownloadProgress($step) {
    if (-not $step -or ($step.Kind -ne 'download' -and $step.Kind -ne 'urlget')) { Hide-DownloadProgress; return }
    [double]$done = 0; [double]$total = 0
    if ($step.Kind -eq 'download') {
        # winget prints "12.0 MB / 57.0 MB" while it downloads
        $txt = Read-TailText $step.Out
        $ms = [regex]::Matches($txt, '([\d]+(?:[\.,]\d+)?)\s*(B|KB|MB|GB)\s*/\s*([\d]+(?:[\.,]\d+)?)\s*(B|KB|MB|GB)')
        if ($ms.Count -gt 0) {
            $m = $ms[$ms.Count - 1]
            $done = ConvertTo-Bytes $m.Groups[1].Value $m.Groups[2].Value
            $total = ConvertTo-Bytes $m.Groups[3].Value $m.Groups[4].Value
        }
        if ($done -le 0) { $done = Get-FolderBytes $step.Tmp }
    } else {
        try { if ($step.File -and (Test-Path -LiteralPath $step.File)) { $done = (New-Object IO.FileInfo($step.File)).Length } } catch { }
        try {
            $lf = $step.Out + '.len'
            if (Test-Path -LiteralPath $lf) { $total = [double]((Read-Text $lf).Trim()) }
        } catch { }
    }
    # speed, smoothed over the last few seconds
    $now = [DateTime]::UtcNow
    if (-not $step.DlT) { $step.DlT = $now; $step.DlB = $done; $step.DlSpeed = 0 }
    $secs = ($now - $step.DlT).TotalSeconds
    if ($secs -ge 1) {
        $sp = [math]::Max(0, ($done - $step.DlB) / $secs)
        if ($step.DlSpeed -gt 0) { $sp = ($step.DlSpeed * 0.5) + ($sp * 0.5) }
        $step.DlSpeed = $sp; $step.DlT = $now; $step.DlB = $done
    }
    $pct = -1
    if ($total -gt 0) { $pct = [int][math]::Min(100, [math]::Floor(100 * $done / $total)) }
    $name = [string]$step.App.name
    if ($script:Prog -and $script:Prog.dlBox) {
        try {
            $script:Prog.dlBox.Visibility = 'Visible'
            $script:Prog.dlName.Text = ((T 'dl_now') -f $name)
            if ($pct -ge 0) {
                $script:Prog.dl.IsIndeterminate = $false; $script:Prog.dl.Value = $pct; $script:Prog.dlPct.Text = ([string]$pct + '%')
                $info = ((T 'dl_of') -f (Format-Size $done), (Format-Size $total))
            } else {
                $script:Prog.dl.IsIndeterminate = $true; $script:Prog.dlPct.Text = ''
                if ($done -gt 0) { $info = (Format-Size $done) } else { $info = (T 'dl_starting') }
            }
            if ($step.DlSpeed -gt 0) { $info += '   ' + ((T 'dl_speed') -f (Format-Size $step.DlSpeed)) }
            $script:Prog.dlInfo.Text = $info
        } catch { }
    }
    try {
        $n = [math]::Min($script:JobTotal, $script:JobDone + 1)
        $t = ((T 'job_progress') -f $n, $script:JobTotal, $name)
        if ($pct -ge 0) { $t += '  -  ' + [string]$pct + '%' }
        $script:txtStatus.Text = $t
    } catch { }
}

function Set-Busy([bool]$busy) {
    foreach ($b in $script:btnTweaks, $script:btnCleaner, $script:btnLang, $script:btnDrivers, $script:btnCheck, $script:btnUpdate, $script:btnAdd, $script:btnEdit, $script:btnSettings, $script:btnSaveSet, $script:btnSelAll, $script:btnInstall, $script:insDl, $script:insInst) { $b.IsEnabled = -not $busy }
    $script:lstSets.IsEnabled = -not $busy
    $script:btnStop.IsEnabled = $true
    if ($busy) { $script:btnStop.Visibility = 'Visible' } else { $script:btnStop.Visibility = 'Collapsed'; Update-InstallButton }
    Update-UpdateButtons
}

function Begin-Job([string]$mode, [int]$total) {
    $script:JobMode = $mode
    $script:JobTotal = $total
    $script:JobDone = 0
    $script:StopRequested = $false
    $script:Stats = @{ ok = 0; fail = 0; skip = 0; new = 0 }
    $script:Results.Clear()
    $script:Cur = $null
    $script:JobRunning = $true
    $script:bar.Value = 0
    Set-Busy $true
    if ($mode -eq 'install') { Open-Progress (T 'prog_install') }
    elseif ($mode -eq 'update') { Open-Progress (T 'prog_update') }
    elseif ($mode -eq 'usb') { Open-Progress (T 'prog_usb') }
    Write-Log ("Job started: $mode, $total apps")
}

function Update-Progress([string]$label) {
    if ($script:JobTotal -gt 0) { $script:bar.Value = [math]::Min(100, [int](100 * $script:JobDone / $script:JobTotal)) }
    if ($label) {
        $n = [math]::Min($script:JobTotal, $script:JobDone + 1)
        $script:txtStatus.Text = ((T 'job_progress') -f $n, $script:JobTotal, $label)
    }
    if ($script:Prog) {
        try {
            $script:Prog.bar.Value = $script:bar.Value
            $script:Prog.pct.Text = ([string][int]$script:bar.Value + '%')
            if ($label) { $script:Prog.cur.Text = $script:txtStatus.Text }
        } catch { }
    }
}

function Finish-App($app, [string]$result, [string]$kind, [string]$text) {
    # keep the list on disk current after every app, so nothing is lost if the app is closed mid-run
    if ($result -eq 'ok' -and $script:JobMode -ne 'check') { try { Save-Apps } catch { } }
    $script:JobDone++
    if ($script:Stats.ContainsKey($result)) { $script:Stats[$result]++ }
    Set-Override $app $kind $text
    [void]$script:Results.Add(('{0}: {1}' -f $app.name, $text))
    $mark = '[OK]  '
    if ($result -eq 'fail') { $mark = '[FAIL]' } elseif ($result -eq 'skip') { $mark = '[SKIP]' }
    Add-ProgressLine ('{0} {1}: {2}' -f $mark, $app.name, $text)
    Write-Log ('{0}: {1}' -f $app.name, $text)
    Update-Progress ''
}

function Start-Step($step) {
    $app = $step.App
    switch ($step.Kind) {
        'restore' {
            $script:txtStatus.Text = (T 'restore_point')
            $cmd = '-NoProfile -ExecutionPolicy Bypass -Command "Checkpoint-Computer -Description ''USB App Installer'' -RestorePointType APPLICATION_INSTALL"'
            return (Start-Proc 'powershell.exe' $cmd $true $null)
        }
        'install' {
            Update-Progress $app.name
            if (-not (Test-AppFile $app)) { $step.Skip = 'nofile'; return $null }
            if ($app.shaOk -eq 'no') { $step.Skip = 'hashbad'; return $null }
            if ($script:S.ifInstalled -eq 'skip' -and (Find-Installed $app) -and -not (Test-PcOlder $app)) { $step.Skip = 'installed'; return $null }
            Set-Override $app 'new' (T 'st_installing')
            $path = Get-AppFile $app
            $ext = [IO.Path]::GetExtension($path).ToLower()
            $sw = ''
            if ($script:S.silent) { $sw = [string]$app.silentArgs }
            if ($ext -eq '.zip' -or $app.type -in @('unsupported', 'portable') -or ([IO.Path]::GetFileName($path) -match '_portable_')) {
                # no installer of its own: unpack to Program Files, or run the setup program inside the zip
                $helper = Join-Path $AppDir 'Portable.ps1'
                if (-not (Test-Path -LiteralPath $helper)) { $step.Skip = 'unsupported'; return $null }
                $cmd = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Src "{1}" -Name "{2}" -Id "{3}" -Version "{4}" -SilentArgs "x:{5}"' -f $helper, $path, ([string]$app.name -replace '"', ''), $app.id, ([string]$app.version -replace '"', ''), ($sw -replace '"', '')
                return (Start-Proc 'powershell.exe' $cmd $true $null)
            }
            if ($ext -eq '.msi') {
                # Stop Windows Installer from closing File Explorer and other running programs during a silent install.
                if ($script:S.silent -and $sw -notmatch 'MSIRESTARTMANAGERCONTROL') { $sw = ($sw + ' MSIRESTARTMANAGERCONTROL=Disable').Trim() }
                $step.MsiLog = Join-Path $TmpDir ('msi-' + $app.id + '.log')
                if (Test-Path -LiteralPath $step.MsiLog) { Remove-Item -LiteralPath $step.MsiLog -Force -ErrorAction SilentlyContinue }
                return (Start-Proc 'msiexec.exe' ('/i "{0}" {1} /l*v "{2}"' -f $path, $sw, $step.MsiLog) $false $null)
            }
            if ($ext -in @('.msix', '.msixbundle', '.appx', '.appxbundle')) {
                $cmd = '-NoProfile -ExecutionPolicy Bypass -Command "Add-AppxPackage -Path ''{0}''"' -f $path.Replace("'", "''")
                return (Start-Proc 'powershell.exe' $cmd $true $null)
            }
            if ($ext -eq '.exe') {
                if ($script:S.silent -and $app.type -eq 'inno' -and $sw -notmatch 'NOCLOSEAPPLICATIONS') { $sw = ($sw + ' /NOCLOSEAPPLICATIONS /NORESTARTAPPLICATIONS').Trim() }
                return (Start-Proc $path $sw $false (Split-Path -Parent $path))
            }
            $step.Skip = 'unsupported'
            return $null
        }
        'favicon' {
            $step.File = Join-Path $TmpDir ('webicon-' + $app.id + '.png')
            if (Test-Path -LiteralPath $step.File) { Remove-Item -LiteralPath $step.File -Force }
            $url = 'https://www.google.com/s2/favicons?sz=64&domain=' + $step.Host
            $cmd = '-NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; (New-Object Net.WebClient).DownloadFile(''{0}'',''{1}'')"' -f $url, $step.File.Replace("'", "''")
            return (Start-Proc 'powershell.exe' $cmd $true $null)
        }
        'usbcopy' {
            $script:txtStatus.Text = ((T 'usb_copying') -f $step.Drive)
            $src = $Root.TrimEnd('\')
            $a = '"{0}" "{1}." /E /R:1 /W:1 /NP /NFL /NDL /XD "{2}" /XF "USB App Installer.exe" "USB App Installer for Windows.exe"' -f $src, $step.Drive, (Join-Path $src 'Data\tmp')
            return (Start-Proc 'robocopy.exe' $a $true $null)
        }
        'usbexe' {
            $script:txtStatus.Text = (T 'usb_exe')
            $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
            if (-not (Test-Path -LiteralPath $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
            $cs = Join-Path $step.Drive 'App\Launcher.cs'
            if (-not (Test-Path -LiteralPath $csc) -or -not (Test-Path -LiteralPath $cs)) { $step.Skip = 'nocsc'; return $null }
            $a = '/nologo /target:winexe /optimize+ /r:System.Windows.Forms.dll'
            $ico = Join-Path $step.Drive 'App\icon.ico'
            if (Test-Path -LiteralPath $ico) { $a += ' /win32icon:"' + $ico + '"' }
            $a += ' /out:"' + (Join-Path $step.Drive $ExeName) + '" "' + $cs + '"'
            return (Start-Proc $csc $a $true $null)
        }
        'verify' {
            Set-Override $app 'new' (T 'st_verifying')
            $step.Out = Join-Path $TmpDir ('hash-' + $app.id + '.txt')
            if (Test-Path -LiteralPath $step.Out) { Remove-Item -LiteralPath $step.Out -Force }
            $vf = Get-AppFile $app
            $cmd = '-NoProfile -ExecutionPolicy Bypass -Command "(Get-FileHash -LiteralPath ''{0}'' -Algorithm SHA256).Hash | Set-Content -LiteralPath ''{1}'' -Encoding ASCII"' -f $vf.Replace("'", "''"), $step.Out.Replace("'", "''")
            return (Start-Proc 'powershell.exe' $cmd $true $null)
        }
        'post' {
            Set-Override $app 'new' (T 'st_post')
            $c = ([string]$app.postCmd).Replace('{root}', $Root).Replace('{extras}', $ExtrasDir)
            Ensure-Dir $ExtrasDir
            return (Start-Proc 'cmd.exe' ('/d /c "' + $c + '"') ([bool]$script:S.silent) $ExtrasDir)
        }
        'findid' {
            Set-Override $app 'none' (T 'st_findid')
            $step.Out = Join-Path $TmpDir ('find-' + $app.id + '.txt')
            $q = (Get-AppSearchName $app) -replace '["&|<>^%!]', ''
            return (Start-Cmd ('winget search "{0}" --source winget --accept-source-agreements' -f $q) $step.Out)
        }
        'check' {
            Update-Progress $app.name
            Set-Override $app 'none' (T 'st_checking')
            $step.Out = Join-Path $TmpDir ('show-' + $app.id + '.txt')
            $cmd = 'winget show --id "{0}" -e --source winget --accept-source-agreements' -f $app.wingetId
            if ($step.Retried -and -not $script:WgRefreshed) {
                # the first failure in this session: refresh the winget catalogue once, then try again
                $script:WgRefreshed = $true
                $cmd = 'winget source update --name winget >nul 2>&1 & ' + $cmd
            }
            return (Start-Cmd $cmd $step.Out)
        }
        'download' {
            Update-Progress $app.name
            Set-Override $app 'new' (T 'st_downloading')
            $step.Tmp = Join-Path $TmpDir ('dl-' + $app.id)
            if (Test-Path -LiteralPath $step.Tmp) { Remove-Item -LiteralPath $step.Tmp -Recurse -Force }
            Ensure-Dir $step.Tmp
            $step.Out = Join-Path $TmpDir ('dl-' + $app.id + '.txt')
            $cmd = 'winget download --id "{0}" -e --source winget -d "{1}" --accept-source-agreements --accept-package-agreements' -f $app.wingetId, $step.Tmp
            if (-not $step.Plain) {
                if ($script:S.arch -match '^(x64|x86|arm64)$') { $cmd += ' --architecture ' + $script:S.arch }
                if ($script:S.locale -match '^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$') { $cmd += ' --locale ' + $script:S.locale }
            }
            return (Start-Cmd $cmd $step.Out)
        }
        'urlget' {
            Update-Progress $app.name
            Set-Override $app 'new' (T 'st_downloading')
            $step.Tmp = Join-Path $TmpDir ('dl-' + $app.id)
            if (Test-Path -LiteralPath $step.Tmp) { Remove-Item -LiteralPath $step.Tmp -Recurse -Force }
            Ensure-Dir $step.Tmp
            $url = [string]$app.url
            if ($step.Url) { $url = [string]$step.Url }
            if ($url -match '^github:') {
                $gh = Resolve-GithubLatest $url
                if (-not $gh) { $step.Skip = 'ghfail'; return $null }
                $url = [string]$gh.url; $step.Ver = [string]$gh.ver
            }
            $name = ''
            try { $name = [Uri]::UnescapeDataString([IO.Path]::GetFileName(([Uri]$url).AbsolutePath)) } catch { }
            if ($url -match '^file:') {
                # a file on this PC: copy it once; if it is not here (other PC) or unchanged, keep what the stick has
                $lp = ''
                try { $lp = ([Uri]$app.url).LocalPath } catch { }
                $haveIt = Test-AppFile $app
                if ($haveIt) {
                    $same = $false
                    try { if ($lp -and (Test-Path -LiteralPath $lp)) { $same = ((Get-Item -LiteralPath $lp).Length -eq (Get-Item -LiteralPath (Get-AppFile $app)).Length) } else { $same = $true } } catch { $same = $true }
                    if ($same) { $step.Skip = 'keep'; return $null }
                } elseif (-not $lp -or -not (Test-Path -LiteralPath $lp)) { $step.Skip = 'nosrc'; return $null }
            }
            if ($name -notmatch '\.(exe|msi|msix|msixbundle|appx|appxbundle|zip)$') {
                if ($app.file) { $name = [IO.Path]::GetFileName($app.file) } else { $name = $app.id + '.exe' }
            }
            $step.File = Join-Path $step.Tmp $name
            $step.Out = Join-Path $TmpDir ('dl-' + $app.id + '.txt')
            if (Test-Path -LiteralPath $step.Out) { Remove-Item -LiteralPath $step.Out -Force }
            if (Test-Path -LiteralPath ($step.Out + '.len')) { Remove-Item -LiteralPath ($step.Out + '.len') -Force }
            # try as a browser first, then plainly: some download servers accept only one of the two
            $dl = @'
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$u = '@URL@'; $f = '@FILE@'; $o = '@OUT@'; $msg = ''
if ($u -match '^file:') {
    try { Copy-Item -LiteralPath ([Uri]$u).LocalPath -Destination $f -Force; exit 0 }
    catch { try { [IO.File]::WriteAllText($o, $_.Exception.Message) } catch { }; exit 1 }
}
try {
    $hq = [Net.WebRequest]::Create($u); $hq.Method = 'HEAD'; $hq.Timeout = 15000
    if ($hq -is [Net.HttpWebRequest]) { $hq.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)' }
    $hr = $hq.GetResponse(); $hl = $hr.ContentLength; $hr.Close()
    if ($hl -gt 0) { [IO.File]::WriteAllText($o + '.len', [string]$hl) }
} catch { }
foreach ($ua in @('Mozilla/5.0 (Windows NT 10.0; Win64; x64)', '')) {
    try {
        if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force }
        $wc = New-Object Net.WebClient
        if ($ua) { $wc.Headers.Add('User-Agent', $ua) }
        if ($u -match '^https?://[^/]*amd\.com/') { $wc.Headers.Add('Referer', 'https://www.amd.com/') }
        if ($u -match '^https?://[^/]*intel\.com/') { $wc.Headers.Add('Referer', 'https://www.intel.com/') }
        if ($ua) { $wc.Headers.Add('Accept', '*/*') }
        $wc.DownloadFile($u, $f)
        if ((Test-Path -LiteralPath $f) -and (Get-Item -LiteralPath $f).Length -gt 0) { exit 0 }
        $msg += 'empty file; '
    } catch {
        $m = $_.Exception.Message
        if ($_.Exception.InnerException) { $m += ' / ' + $_.Exception.InnerException.Message }
        $msg += $m + '; '
    }
}
try { [IO.File]::WriteAllText($o, $msg) } catch { }
exit 1
'@
            $dl = $dl.Replace('@URL@', $url.Replace("'", "''")).Replace('@FILE@', $step.File.Replace("'", "''")).Replace('@OUT@', $step.Out.Replace("'", "''"))
            $cmd = '-NoProfile -ExecutionPolicy Bypass -EncodedCommand ' + [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($dl))
            return (Start-Proc 'powershell.exe' $cmd $true $null)
        }
    }
    return $null
}

function Install-Downloaded($app, [string]$srcFile, [string]$version, [string]$type, [string]$manifestSilent) {
    $repo = Get-RepoDir
    $dir = Join-Path $repo $app.id
    Ensure-Dir $dir
    $old = Join-Path $dir '_old'
    $existing = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue)
    if ($existing.Count -gt 0) {
        if ($script:S.keepBackup) {
            if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force }
            Ensure-Dir $old
            foreach ($f in $existing) { Move-Item -LiteralPath $f.FullName -Destination (Join-Path $old $f.Name) -Force }
        } else {
            foreach ($f in $existing) { Remove-Item -LiteralPath $f.FullName -Force }
        }
    }
    if (-not $script:S.keepBackup -and (Test-Path -LiteralPath $old)) { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue }
    $name = [IO.Path]::GetFileName($srcFile)
    Move-Item -LiteralPath $srcFile -Destination (Join-Path $dir $name) -Force
    $app.file = (Join-Path $app.id $name)
    if ($script:IconCache.ContainsKey([string]$app.id) -and $null -eq $script:IconCache[[string]$app.id]) { $script:IconCache.Remove([string]$app.id) }
    $app.version = $version
    $app.shaOk = ''; $app.sha256 = ''; $app.shaKey = ''; $app.shaList = ''
    $app.latest = $version
    $ext = [IO.Path]::GetExtension($name).ToLower()
    if ($ext -eq '.zip' -or $type -in @('zip', 'portable')) { $app.type = 'portable' }
    elseif ($type) { $app.type = $type }
    if (-not $app.silentCustom) { $app.silentArgs = (Get-SilentDefault $ext $type $manifestSilent) }
}

function Complete-Step($step, [int]$code) {
    $app = $step.App
    switch ($step.Kind) {
        'restore' { Write-Log ("Restore point step finished with code $code") }
        'install' {
            if ($step.Skip -eq 'installed') { Finish-App $app 'skip' 'ok' (T 'st_skip'); return }
            if ($step.Skip -eq 'nofile') { Finish-App $app 'fail' 'err' (T 'st_none'); return }
            if ($step.Skip -eq 'unsupported') { Finish-App $app 'fail' 'err' (T 'st_unsupported'); return }
            if ($step.Skip -eq 'hashbad') { Finish-App $app 'fail' 'err' (T 'st_hashbad'); return }
            if ($step.Error) { Finish-App $app 'fail' 'err' ((T 'st_fail') -f 'start'); if ($script:S.onFail -eq 'stop') { $script:StopRequested = $true }; return }
            if ($code -in @(0, 3010, 1641)) {
                if ($script:S.runPost -and $app.postCmd) { $script:Queue.Insert(0, @{ Kind = 'post'; App = $app }) }
                else { Finish-App $app 'ok' 'ok' (T 'st_done') }
            }
            else {
                $why = Get-InstallFailReason $code $step.MsiLog
                if ($why) { Write-Log ($app.name + ': install failed (' + $code + '): ' + $why) }
                $msg = ((T 'st_fail') -f $code)
                if ($why) { $msg += ': ' + $why }
                Finish-App $app 'fail' 'err' $msg
                if ($script:S.onFail -eq 'stop') { $script:StopRequested = $true }
            }
        }
        'favicon' {
            try {
                if ((Test-Path -LiteralPath $step.File) -and (Get-Item -LiteralPath $step.File).Length -gt 100) {
                    $icoDir = Join-Path $DataDir 'icons'
                    Ensure-Dir $icoDir
                    Move-Item -LiteralPath $step.File -Destination (Join-Path $icoDir ($app.id + '.web.png')) -Force
                    if ($script:IconCache.ContainsKey([string]$app.id)) { $script:IconCache.Remove([string]$app.id) }
                    Update-Row $app
                }
            } catch { Write-Log ('Web icon failed for ' + $app.name + ': ' + $_.Exception.Message) }
        }
        'usbcopy' {
            $script:JobDone++; Update-Progress ''
            Write-Log ("Copy to $($step.Drive) finished with robocopy code $code")
            if ($step.Error -or $code -ge 8) { $script:UsbState.fail = $code; $script:Queue.Clear() }
        }
        'usbexe' {
            $script:JobDone++; Update-Progress ''
            $ok = (-not $step.Skip) -and (-not $step.Error) -and $code -eq 0 -and (Test-Path -LiteralPath (Join-Path $step.Drive $ExeName))
            $script:UsbState.exe = $ok
            Write-Log ("Building the .exe on $($step.Drive): ok=$ok code=$code")
        }
        'verify' {
            $h = ''
            try { $h = (Read-Text $step.Out).Trim().ToLower() } catch { $h = '' }
            if ($h -match '^[0-9a-f]{64}$') {
                try {
                    $fi = Get-Item -LiteralPath (Get-AppFile $app)
                    $app.sha256 = $h
                    $app.shaKey = ([string]$fi.Length + '|' + [string]$fi.LastWriteTimeUtc.Ticks)
                } catch { }
                $list = @(([string]$app.shaList) -split ',' | Where-Object { $_ })
                if ($list.Count -eq 0) { $app.shaOk = ''; Finish-App $app 'ok' 'ok' (T 'st_updated') }
                elseif ($list -contains $h) { $app.shaOk = 'yes'; Finish-App $app 'ok' 'ok' (T 'st_updated') }
                else {
                    $app.shaOk = 'no'
                    Write-Log ("HASH MISMATCH for $($app.name): file $h, catalogue " + [string]$app.shaList)
                    Finish-App $app 'fail' 'err' (T 'st_hashbad')
                }
            } else {
                Write-Log ("Could not compute the hash for $($app.name)")
                Finish-App $app 'ok' 'ok' (T 'st_updated')
            }
        }
        'post' {
            if ($step.Error -or $code -ne 0) { Finish-App $app 'fail' 'err' ((T 'st_postfail') -f $code) }
            else { Finish-App $app 'ok' 'ok' (T 'st_done') }
        }
        'findid' {
            $found = @()
            try { $found = @(Read-WingetSearch (Read-Text $step.Out)) } catch { }
            $best = $null
            try { $best = Select-WingetMatch $app $found } catch { }
            if (-not $best) {
                Write-Log ("No catalogue match for '" + $app.name + "' (old ID " + $app.wingetId + ", " + $found.Count + " search results)")
                Finish-App $app 'fail' 'err' (T 'st_idmissing')
                return
            }
            Write-Log ("Catalogue ID for '" + $app.name + "' changed: " + $app.wingetId + ' -> ' + $best.id)
            $app.wingetId = [string]$best.id
            $script:Queue.Insert(0, @{ Kind = $step.Then; App = $app; Found = $true })
        }
        'check' {
            $txt = Read-Text $step.Out
            $m = [regex]::Match($txt, '(?m)^\s*Version:\s*(\S+)')
            $latest = ''
            if ($m.Success) { $latest = $m.Groups[1].Value }
            if ($step.Error -or ($code -ne 0 -and -not $latest)) {
                $why = ''
                try { $why = ((([string]$txt) -replace '[^\x20-\x7E\r\n]', ' ' -split "`r?`n" | Where-Object { $_.Trim().Length -gt 3 } | Select-Object -Last 2) -join ' | ') } catch { }
                if ($why.Length -gt 300) { $why = $why.Substring(0, 300) }
                Write-Log ("Check failed for '" + $app.id + "' (code " + $code + "): " + $step.Error + ' ' + $why)
                if (-not $step.Retried -and -not $script:StopRequested) {
                    $step.Retried = $true
                    $step.Error = $null
                    $script:Queue.Insert(0, $step)
                    return
                }
                if ($txt -match 'No package found' -and -not $step.Found -and -not $script:StopRequested) {
                    $script:Queue.Insert(0, @{ Kind = 'findid'; App = $app; Then = 'check' })
                    return
                }
                if ($step.Found) { Finish-App $app 'fail' 'err' (T 'st_idmissing'); return }
                Finish-App $app 'fail' 'err' (T 'st_checkfail')
                return
            }
            if ($latest) { $app.latest = $latest }
            $mh = [regex]::Match($txt, '(?m)^\s*(Homepage|Publisher Url|Publisher Support Url):\s*(https?://\S+)')
            if ($mh.Success) { $app.homepage = $mh.Groups[2].Value }
            try {
                if (-not $app.description -and -not $script:AppDesc.ContainsKey([string]$app.id)) {
                    $md = [regex]::Match($txt, '(?ms)^Description:[ \t]*(.*?)(?=^\S[^\r\n]*:|\z)')
                    if ($md.Success) {
                        $dsc = ($md.Groups[1].Value -replace '\s+', ' ').Trim()
                        if ($dsc.Length -gt 280) { $dsc = $dsc.Substring(0, 277) + '...' }
                        if ($dsc) { $app.description = $dsc }
                    }
                }
            } catch { }
            try {
                $icoDir = Join-Path $DataDir 'icons'
                $hostName = ''
                if ($app.homepage) { try { $hostName = ([Uri]$app.homepage).Host } catch { $hostName = '' } }
                if ($hostName -match '^[A-Za-z0-9\.\-]+$' -and -not (Test-Path -LiteralPath (Join-Path $icoDir ($app.id + '.png'))) -and -not (Test-Path -LiteralPath (Join-Path $icoDir ($app.id + '.web.png')))) {
                    $script:Queue.Insert(0, @{ Kind = 'favicon'; App = $app; Host = $hostName })
                }
            } catch { }
            $has = Test-AppFile $app
            $newer = (-not $has) -or (-not $latest) -or ($latest -ne $app.version)
            if ($script:JobMode -eq 'check') {
                $script:JobDone++
                [void]$script:Override.Remove([string]$app.id)
                if ($has -and $latest -and $latest -ne $app.version) { $script:Stats['new']++ }
                Update-Row $app
                Update-Progress ''
                return
            }
            if ($newer) {
                $script:Queue.Insert(0, @{ Kind = 'download'; App = $app })
            } else {
                Finish-App $app 'skip' 'ok' (T 'st_uptodate')
            }
        }
        'download' {
            $inst = $null
            if (-not $step.Error -and $code -eq 0 -and (Test-Path -LiteralPath $step.Tmp)) {
                # winget may also fetch helper packages into a Dependencies folder; the app itself is outside it
                $cand = @(Get-ChildItem -LiteralPath $step.Tmp -File -Recurse | Where-Object { $_.Extension -notin @('.yaml', '.yml', '.txt', '.json') })
                $main = @($cand | Where-Object { $_.FullName -notmatch '\\Dependencies\\' })
                if ($main.Count -gt 0) { $cand = $main }
                $inst = $cand | Sort-Object Length -Descending | Select-Object -First 1
            }
            if (-not $inst) {
                if (-not $step.Plain) {
                    $script:Queue.Insert(0, @{ Kind = 'download'; App = $app; Plain = $true })
                    return
                }
                $full = (Read-Text $step.Out)
                $tail = $full
                if ($tail.Length -gt 400) { $tail = $tail.Substring($tail.Length - 400) }
                Write-Log ("Download output for $($app.name): " + ($tail -replace '\s+', ' '))
                if ($full -match 'No package found' -and -not $step.Found -and -not $script:StopRequested) {
                    $script:Queue.Insert(0, @{ Kind = 'findid'; App = $app; Then = 'download' })
                    return
                }
                # winget was refused by the server (for example 403): fetch the same installer address directly, as a browser
                $mu = [regex]::Match($full, 'Downloading\s+(https?://[^\s"]+)')
                if ($mu.Success) {
                    Write-Log ("Trying the installer address directly for $($app.name): " + $mu.Groups[1].Value)
                    $script:Queue.Insert(0, @{ Kind = 'urlget'; App = $app; Url = $mu.Groups[1].Value; Ver = [string]$app.latest })
                    return
                }
                Finish-App $app 'fail' 'err' (T 'st_dlfail')
                return
            }
            $ver = [string]$app.latest; $type = ''; $ms = ''; $hashes = @()
            $yaml = Get-ChildItem -LiteralPath $step.Tmp -File -Recurse | Where-Object { $_.Extension -in @('.yaml', '.yml') } | Select-Object -First 1
            if ($yaml) {
                $y = Read-Text $yaml.FullName
                $m = [regex]::Match($y, '(?m)^PackageVersion:\s*[''"]?([^''"\r\n]+)')
                if ($m.Success) { $ver = $m.Groups[1].Value.Trim() }
                $m = [regex]::Match($y, '(?m)^\s*-?\s*InstallerType:\s*(\S+)')
                if ($m.Success) { $type = $m.Groups[1].Value.Trim() }
                $m = [regex]::Match($y, '(?m)^\s*Silent:\s*(.+)$')
                if ($m.Success) { $ms = $m.Groups[1].Value.Trim().Trim('''"') }
                foreach ($hm in [regex]::Matches($y, '(?im)^\s*-?\s*InstallerSha256:\s*[''"]?([0-9A-Fa-f]{64})')) {
                    $hv = $hm.Groups[1].Value.ToLower()
                    if ($hashes -notcontains $hv) { $hashes += $hv }
                }
            }
            if (-not $ver) { $ver = (Get-Date).ToString('yyyy-MM-dd') }
            if ((Test-AppFile $app) -and $ver -eq $app.version) {
                $app.latest = $ver
                Finish-App $app 'skip' 'ok' (T 'st_uptodate')
            } else {
                Install-Downloaded $app $inst.FullName $ver $type $ms
                $app.shaList = ($hashes -join ',')
                $script:Queue.Insert(0, @{ Kind = 'verify'; App = $app })
            }
            Remove-Item -LiteralPath $step.Tmp -Recurse -Force -ErrorAction SilentlyContinue
        }
        'urlget' {
            if ($step.Skip -eq 'keep') { Finish-App $app 'skip' 'ok' (T 'st_uptodate'); return }
            if ($step.Skip -eq 'ghfail') { Finish-App $app 'fail' 'err' (T 'st_dlfail'); return }
            if ($step.Skip -eq 'nosrc') { Write-Log ("Source file for '" + $app.id + "' is not on this PC: " + $app.url); Finish-App $app 'fail' 'err' (T 'st_nosrc'); return }
            $ok = (-not $step.Error) -and $code -eq 0 -and (Test-Path -LiteralPath $step.File)
            if ($ok) { $ok = ((Get-Item -LiteralPath $step.File).Length -gt 0) }
            if (-not $ok) {
                $why = ''
                try { if ($step.Out -and (Test-Path -LiteralPath $step.Out)) { $why = (Read-Text $step.Out) } } catch { }
                Write-Log ("Direct download failed for '" + $app.id + "' (code " + $code + "): " + $step.Error + ' ' + $why)
                Finish-App $app 'fail' 'err' (T 'st_dlfail'); return
            }
            $ver = ''
            if ($step.Ver) { $ver = [string]$step.Ver }
            if (-not $ver) { try { $ver = [string][Diagnostics.FileVersionInfo]::GetVersionInfo($step.File).ProductVersion } catch { } }
            if (-not $ver) { $ver = (Get-Date).ToString('yyyy-MM-dd') }
            Install-Downloaded $app $step.File $ver.Trim() $app.type ''
            Finish-App $app 'ok' 'ok' (T 'st_updated')
            Remove-Item -LiteralPath $step.Tmp -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function End-Job {
    $script:JobRunning = $false
    $mode = $script:JobMode
    Set-Busy $false
    $script:bar.Value = 0
    try { Save-Apps } catch { }
    $script:Installed = @(Get-InstalledList)
    foreach ($a in $script:Apps) { Update-Row $a }
    Update-StatusBar
    Update-Inspector
    $st = $script:Stats
    Write-Log ("Job finished: $mode")
    Start-IconFetch
    if ($mode -eq 'install') {
        try {
            if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
                Write-Log 'File Explorer was not running after the install; starting it again'
                [void](Start-Proc 'explorer.exe' '' $false $null)
            }
        } catch { }
        $text = ((T 'job_install_end') -f $st.ok, $st.fail, $st.skip)
        $script:txtStatus.Text = $text
        if ($script:S.afterFinish -eq 'summary' -and -not $script:Prog) {
            Msg ($text + "`r`n`r`n" + (@($script:Results) -join "`r`n"))
        } elseif ($script:S.afterFinish -eq 'restart') {
            if (Ask (T 'msg_confirm_restart')) { [void](Start-Proc 'shutdown.exe' '/r /t 15' $true $null) }
        }
    } elseif ($mode -eq 'usb') {
        $u = $script:UsbState
        if ($null -ne $u.fail) { $text = ((T 'usb_fail') -f $u.fail); $script:txtStatus.Text = $text; Msg $text 'Warning' }
        elseif ($u.exe) { $text = ((T 'usb_done') -f $u.drive); $script:txtStatus.Text = $text; Msg $text }
        else { $text = ((T 'usb_done_noexe') -f $u.drive); $script:txtStatus.Text = $text; Msg $text 'Warning' }
    } elseif ($mode -eq 'update') {
        $script:txtStatus.Text = ((T 'job_update_end') -f $st.ok, $st.fail)
    } else {
        $script:txtStatus.Text = ((T 'job_check_end') -f $st['new'])
    }
    if ($script:Prog) {
        try {
            $script:Prog.bar.Value = 100
            $script:Prog.pct.Text = '100%'
            $script:Prog.cur.Text = $script:txtStatus.Text
            Add-ProgressLine ''
            Add-ProgressLine $script:txtStatus.Text
            $script:Prog.stop.IsEnabled = $false
            $script:Prog.done.IsEnabled = $true
        } catch { }
    }
    if ($mode -eq 'check' -and $script:OfferPending) {
        if ($script:StopRequested) { $script:OfferPending = $false }
        else { try { Show-UpdateOffer } catch { Write-Log ('Update offer failed: ' + $_.Exception.Message) } }
    }
}

function Invoke-JobTick {
    if (-not $script:JobRunning) { return }
    if ($script:Cur) {
        $p = $script:Cur.Proc
        if ($p -and -not $p.HasExited) { try { Update-DownloadProgress $script:Cur.Step } catch { }; return }
        Hide-DownloadProgress
        $code = 0
        if ($p) { try { $code = [int]$p.ExitCode } catch { $code = 0 } }
        $step = $script:Cur.Step
        $script:Cur = $null
        try { Complete-Step $step $code }
        catch {
            Write-Log ('Step error: ' + $_.Exception.Message)
            if ($step.App) { try { Finish-App $step.App 'fail' 'err' ((T 'st_fail') -f 'error') } catch { } }
        }
        return
    }
    if ($script:StopRequested) {
        $keep = $null
        if ($script:Queue.Count -gt 0 -and ($script:Queue[0].Kind -eq 'post' -or $script:Queue[0].Kind -eq 'verify')) { $keep = $script:Queue[0] }
        $script:Queue.Clear()
        if ($keep) { [void]$script:Queue.Add($keep) }
    }
    if ($script:Queue.Count -eq 0) { End-Job; return }
    $step = $script:Queue[0]
    $script:Queue.RemoveAt(0)
    $proc = $null
    try {
        $proc = @(Start-Step $step) | Where-Object { $_ -is [System.Diagnostics.Process] } | Select-Object -First 1
    } catch {
        $step.Error = $_.Exception.Message
        Write-Log ('Start error: ' + $step.Error)
    }
    $script:Cur = @{ Step = $step; Proc = $proc }
}

function Start-InstallJob($onlyIds) {
    $ids = @(Get-SelectedIds)
    if ($onlyIds) { $ids = @($onlyIds) }
    if ($ids.Count -eq 0) { Msg (T 'msg_none_selected'); return }
    $script:Override = @{}
    $script:Queue.Clear()
    if ($script:S.restorePoint) { [void]$script:Queue.Add(@{ Kind = 'restore' }) }
    foreach ($id in $ids) {
        $a = $script:AppById[$id]
        if (-not $a) { continue }
        [void]$script:Queue.Add(@{ Kind = 'install'; App = $a })
        $script:Override[$id] = @{ Kind = 'none'; Text = (T 'st_queued') }
    }
    foreach ($a in $script:Apps) { Update-Row $a }
    Begin-Job 'install' $ids.Count
}

# Check first; when the check ends, offer to download only the apps that have a newer version.
function Start-CheckThenOffer($onlyIds, [bool]$quiet) {
    if ($script:JobRunning) { return }
    $script:OfferIds = $onlyIds
    $script:OfferQuiet = $quiet
    $script:OfferPending = $true
    Start-UpdateJob $true $onlyIds $quiet
    if (-not $script:JobRunning) { $script:OfferPending = $false }
}

function Show-UpdateOffer {
    $script:OfferPending = $false
    $ids = $script:OfferIds
    $upd = New-Object System.Collections.ArrayList
    $missing = New-Object System.Collections.ArrayList
    foreach ($a in $script:Apps) {
        if ($ids -and ($ids -notcontains [string]$a.id)) { continue }
        $has = Test-AppFile $a
        if ($a.source -eq 'winget' -and $a.wingetId) {
            if ($has -and $a.latest -and [string]$a.latest -ne [string]$a.version) { [void]$upd.Add($a) }
            elseif (-not $has) { [void]$missing.Add($a) }
        } elseif ($a.url -match '^((https?|file)://|github:)') {
            if (-not $has) { [void]$missing.Add($a) }
            elseif ($ids) { [void]$upd.Add($a) }                           # ticked own-installer app: fetch it again
        }
    }
    # the automatic check at start only speaks up when there are updates
    if ($script:OfferQuiet -and $upd.Count -eq 0) { return }
    if ($upd.Count -eq 0 -and $missing.Count -eq 0) {
        if (-not $script:OfferQuiet) { Msg (T 'offer_none') }
        return
    }
    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="[[offer_title]]" Width="600" Height="560" MinWidth="460" MinHeight="360" WindowStartupLocation="CenterOwner"
        Background="@Bg@" Foreground="@Fg@" FontSize="13" ShowInTaskbar="False">
  <Window.Resources>@RES@</Window.Resources>
  <DockPanel Margin="16">
    <TextBlock DockPanel.Dock="Top" Text="[[offer_head]]" FontWeight="SemiBold" FontSize="15" Margin="0,0,0,10"/>
    <DockPanel DockPanel.Dock="Bottom" Margin="0,12,0,0">
      <Button x:Name="btnGo" DockPanel.Dock="Right" Content="[[offer_go]]" Style="{StaticResource Primary}" Margin="8,0,0,0" IsDefault="True"/>
      <Button x:Name="btnNo" DockPanel.Dock="Right" Content="[[offer_cancel]]" IsCancel="True"/>
      <StackPanel Orientation="Horizontal">
        <Button x:Name="btnAll" Content="[[offer_sel_all]]" Margin="0,0,6,0"/>
        <Button x:Name="btnNone" Content="[[offer_sel_none]]"/>
      </StackPanel>
    </DockPanel>
    <TextBlock x:Name="txtSum" DockPanel.Dock="Bottom" Foreground="@Sub@" Margin="0,8,0,0"/>
    <Border BorderBrush="@Border@" BorderThickness="1" CornerRadius="8" Background="@Panel@">
      <ScrollViewer VerticalScrollBarVisibility="Auto">
        <StackPanel x:Name="spList" Margin="12,8"/>
      </ScrollViewer>
    </Border>
  </DockPanel>
</Window>
'@
    $w = New-Win $xaml $script:Win
    $sp = $w.FindName('spList'); $sum = $w.FindName('txtSum')
    $boxes = New-Object System.Collections.ArrayList
    $arrow = ' ' + [string][char]0x2192 + ' '
    $bc = New-Object System.Windows.Media.BrushConverter
    $addGroup = {
        param([string]$title, $apps, [bool]$tick)
        if ($apps.Count -eq 0) { return }
        $h = New-Object System.Windows.Controls.TextBlock
        $h.Text = $title; $h.FontWeight = 'SemiBold'; $h.Margin = '0,6,0,4'
        $h.Foreground = $bc.ConvertFromString([string]$script:Theme.Accent)
        [void]$sp.Children.Add($h)
        foreach ($a in ($apps | Sort-Object name)) {
            $cb = New-Object System.Windows.Controls.CheckBox
            $txt = [string]$a.name
            if ((Test-AppFile $a) -and $a.latest -and $a.version) { $txt += '   ' + $a.version + $arrow + $a.latest }
            elseif ($a.latest) { $txt += '   ' + $a.latest }
            $cb.Content = $txt; $cb.Tag = $a; $cb.IsChecked = $tick
            $cb.add_Checked({ & $script:OfferSum }); $cb.add_Unchecked({ & $script:OfferSum })
            [void]$sp.Children.Add($cb); [void]$boxes.Add($cb)
        }
    }
    & $addGroup ((T 'offer_grp_upd') -f $upd.Count) $upd $true
    # apps not on the stick: ticked by default when the user ticked them, or when nothing else is offered
    & $addGroup ((T 'offer_grp_new') -f $missing.Count) $missing ([bool]$ids -or $upd.Count -eq 0)
    $script:OfferBoxes = $boxes; $script:OfferSumText = $sum; $script:OfferGo = $w.FindName('btnGo')
    $script:OfferSum = {
        $n = @($script:OfferBoxes | Where-Object { $_.IsChecked }).Count
        $script:OfferSumText.Text = ((T 'n_selected') -f $n)
        $script:OfferGo.IsEnabled = ($n -gt 0)
    }
    & $script:OfferSum
    $w.FindName('btnAll').add_Click({ foreach ($b in $script:OfferBoxes) { $b.IsChecked = $true } })
    $w.FindName('btnNone').add_Click({ foreach ($b in $script:OfferBoxes) { $b.IsChecked = $false } })
    $pick = @{ list = $null }
    $w.FindName('btnGo').add_Click({
        $pick.list = @($script:OfferBoxes | Where-Object { $_.IsChecked } | ForEach-Object { $_.Tag })
        $w.Close()
    })
    Write-Log ('Download offer: ' + $upd.Count + ' updates, ' + $missing.Count + ' not on the stick')
    [void]$w.ShowDialog()
    if ($pick.list -and $pick.list.Count -gt 0) {
        Write-Log ('Download offer accepted: ' + (($pick.list | ForEach-Object { $_.id }) -join ', '))
        Start-DownloadJob $pick.list
    } else { Write-Log 'Download offer declined' }
}

# "github:owner/repo/file-pattern" means: the newest release of that GitHub project, the file matching the pattern.
function Resolve-GithubLatest([string]$spec) {
    $m = [regex]::Match($spec, '^github:([\w\.\-]+)/([\w\.\-]+)(?:/(.+))?$')
    if (-not $m.Success) { return $null }
    $pat = $m.Groups[3].Value; if (-not $pat) { $pat = '*.exe|*.msi' }
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $wc = New-Object Net.WebClient
        $wc.Headers.Add('User-Agent', 'USB-App-Installer')
        $j = $wc.DownloadString(('https://api.github.com/repos/{0}/{1}/releases/latest' -f $m.Groups[1].Value, $m.Groups[2].Value)) | ConvertFrom-Json
    } catch { Write-Log ('GitHub release lookup failed for ' + $spec + ': ' + $_.Exception.Message); return $null }
    foreach ($pp in $pat.Split('|')) {
        foreach ($as in @($j.assets)) {
            if ([string]$as.name -like $pp.Trim()) { return @{ url = [string]$as.browser_download_url; ver = ([string]$j.tag_name -replace '^[vV]', '') } }
        }
    }
    Write-Log ('GitHub release ' + $j.tag_name + ' has no file matching ' + $pat)
    return $null
}

# Explains common installer error codes, using the Windows Installer log when there is one.
function Get-InstallFailReason($code, [string]$msiLog) {
    $detail = ''
    if ($msiLog -and (Test-Path -LiteralPath $msiLog)) {
        try {
            $t = [IO.File]::ReadAllText($msiLog, [Text.Encoding]::Unicode)
            if ($t -notmatch 'MSI') { $t = [IO.File]::ReadAllText($msiLog) }
            if ($t -match '(?i)newer version of .+ is already installed|A later version of') { return (T 'msi_newer') }
            if ($t -match '(?i)Another version of this product is already installed') { return (T 'msi_1638') }
            $m = [regex]::Matches($t, '(?m)(Error \d{4}\.[^\r\n]{5,200}|CustomAction \S+ returned actual error code \d+[^\r\n]*)')
            if ($m.Count -gt 0) { $detail = $m[0].Value.Trim() }
        } catch { }
    }
    switch ([string]$code) {
        '1618' { return (T 'msi_1618') }
        '1638' { return (T 'msi_1638') }
        '1641' { return (T 'msi_reboot') }
        '1603' { if ($detail) { return ((T 'msi_1603') + ' (' + $detail + ')') } else { return (T 'msi_1603') } }
    }
    return $detail
}

# Download the given apps straight away (their newer version is already known from the check).
function Start-DownloadJob($apps) {
    if (-not (Test-Net)) { Msg (T 'msg_no_net') 'Warning'; return }
    try { Remove-OldInstallers } catch { }
    $script:Override = @{}
    $script:Queue.Clear()
    $count = 0
    foreach ($a in $apps) {
        if ($a.source -eq 'winget' -and $a.wingetId -match '^[\w\.\-\+]+$') { [void]$script:Queue.Add(@{ Kind = 'download'; App = $a }); $count++ }
        elseif ($a.url -match '^((https?|file)://|github:)[^"\s]+$') { [void]$script:Queue.Add(@{ Kind = 'urlget'; App = $a }); $count++ }
        $script:Override[[string]$a.id] = @{ Kind = 'none'; Text = (T 'st_queued') }
    }
    foreach ($a in $script:Apps) { Update-Row $a }
    if ($count -gt 0) { Begin-Job 'update' $count }
}

# Removes installers on the stick that are not the current one of their app (old versions, _old backups).
function Remove-OldInstallers {
    if ($script:S.keepBackup) { return }
    $repo = Get-RepoDir
    foreach ($a in $script:Apps) {
        try {
            if (-not $a.file -or -not (Test-AppFile $a)) { continue }
            $dir = Join-Path $repo ([string]$a.id)
            if (-not (Test-Path -LiteralPath $dir)) { continue }
            $cur = [IO.Path]::GetFileName([string]$a.file)
            foreach ($f in @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue)) {
                if ($f.Name -ne $cur) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue; Write-Log ('Removed old installer ' + $f.FullName) }
            }
            $old = Join-Path $dir '_old'
            if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue; Write-Log ('Removed old versions in ' + $old) }
        } catch { }
    }
}

function Start-UpdateJob([bool]$checkOnly, $onlyIds, [bool]$quiet) {
    if (-not $checkOnly) { try { Remove-OldInstallers } catch { } }
    if (-not (Test-Net)) { if (-not $quiet) { Msg (T 'msg_no_net') 'Warning' }; return }
    $hasWinget = Test-Winget
    $script:Override = @{}
    $script:Queue.Clear()
    $count = 0; $needWinget = $false
    foreach ($a in $script:Apps) {
        if ($onlyIds -and ($onlyIds -notcontains [string]$a.id)) { continue }
        if ($a.source -eq 'winget' -and $a.wingetId -match '^[\w\.\-\+]+$') {
            if (-not $hasWinget) { $needWinget = $true; continue }
            [void]$script:Queue.Add(@{ Kind = 'check'; App = $a }); $count++
        } elseif (-not $checkOnly -and $a.url -match '^((https?|file)://|github:)[^"\s]+$') {
            [void]$script:Queue.Add(@{ Kind = 'urlget'; App = $a }); $count++
        }
    }
    if ($needWinget -and -not $quiet) { Msg (T 'msg_no_winget') 'Warning' }
    foreach ($a in $script:Apps) { Update-Row $a }
    if ($count -eq 0) { if (-not $quiet -and -not $needWinget) { Msg (T 'msg_nothing_to_update') }; return }
    if ($checkOnly) { Begin-Job 'check' $count } else { Begin-Job 'update' $count }
}

# ---------------------------------------------------------------- dialogs
function Search-Winget([string]$q) {
    $q = ($q -replace '["&|<>^%!]', '').Trim()
    $res = @()
    if (-not $q) { return $res }
    $out = Join-Path $TmpDir 'search.txt'
    $p = Start-Cmd ('winget search "{0}" --source winget --accept-source-agreements' -f $q) $out
    if ($p) { [void]$p.WaitForExit(60000) }
    return @(Read-WingetSearch (Read-Text $out))
}

# Reads the table that "winget search" prints into name / id / version entries.
function Read-WingetSearch([string]$text) {
    $res = @()
    $lines = $text -split "[\r\n]+"
    $hi = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^\S+\s+Id\s+\S+') { $hi = $i; break } }
    if ($hi -lt 0) { return $res }
    $h = $lines[$hi]
    $m = [regex]::Match($h, '\bId\s+')
    $idStart = $m.Index
    $verStart = $m.Index + $m.Length
    $verEnd = $h.Length
    $m2 = [regex]::Match($h.Substring($verStart), '^\S+\s+')
    if ($m2.Success -and ($verStart + $m2.Length) -lt $h.Length) { $verEnd = $verStart + $m2.Length }
    for ($i = $hi + 1; $i -lt $lines.Count; $i++) {
        $l = $lines[$i]
        if ($l.Length -le $verStart -or $l -match '^-+$') { continue }
        $name = $l.Substring(0, $idStart).Trim()
        $id = $l.Substring($idStart, $verStart - $idStart).Trim()
        $end = [math]::Min($verEnd, $l.Length)
        $ver = $l.Substring($verStart, $end - $verStart).Trim()
        if ($id -match '^[\w\.\-\+]+$' -and $id.Contains('.')) { $res += @{ name = $name; id = $id; version = $ver } }
    }
    return $res
}

function Show-AppDialog($app, $owner) {
    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="520" SizeToContent="Height" ResizeMode="NoResize" WindowStartupLocation="CenterOwner"
        Background="@Bg@" Foreground="@Fg@" FontSize="13" ShowInTaskbar="False">
  <Window.Resources>@RES@</Window.Resources>
  <StackPanel Margin="14">
    <TextBlock Text="[[f_name]]" Margin="0,0,0,3"/>
    <TextBox x:Name="txtName"/>
    <TextBlock Text="[[f_category]]" Margin="0,10,0,3"/>
    <ComboBox x:Name="cmbCat" IsEditable="True"/>
    <StackPanel x:Name="pnlWinget">
      <TextBlock Text="[[f_winget]]" Margin="0,10,0,3"/>
      <TextBox x:Name="txtWinget" IsReadOnly="True"/>
    </StackPanel>
    <TextBlock Text="[[f_file]]" Margin="0,10,0,3"/>
    <DockPanel>
      <Button x:Name="btnBrowse" DockPanel.Dock="Right" Content="[[f_browse]]" Margin="8,0,0,0"/>
      <TextBox x:Name="txtFile" IsReadOnly="True"/>
    </DockPanel>
    <TextBlock Text="[[f_silent]]" Margin="0,10,0,3"/>
    <TextBox x:Name="txtSilent"/>
    <TextBlock Text="[[f_detect]]" Margin="0,10,0,3"/>
    <TextBox x:Name="txtDetect"/>
    <TextBlock Text="[[f_detect_hint]]" Foreground="@Sub@" FontSize="12" Margin="0,3,0,0" TextWrapping="Wrap"/>
    <TextBlock Text="[[f_post]]" Margin="0,10,0,3"/>
    <TextBox x:Name="txtPost"/>
    <TextBlock Text="[[f_post_hint]]" Foreground="@Sub@" FontSize="12" Margin="0,3,0,0" TextWrapping="Wrap"/>
    <StackPanel x:Name="pnlUrl">
      <TextBlock Text="[[f_url]]" Margin="0,10,0,3"/>
      <TextBox x:Name="txtUrl"/>
    </StackPanel>
    <DockPanel Margin="0,16,0,0">
      <Button x:Name="btnRemove" DockPanel.Dock="Left" Content="[[remove]]"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
        <Button x:Name="btnCancel" Content="[[cancel]]" Margin="0,0,8,0" IsCancel="True"/>
        <Button x:Name="btnOk" Content="[[save]]" Style="{StaticResource Primary}"/>
      </StackPanel>
    </DockPanel>
  </StackPanel>
</Window>
'@
    $w = New-Win $xaml $owner
    $isNew = ($null -eq $app)
    if ($isNew) { $w.Title = (T 'app_title_new') } else { $w.Title = (T 'app_title_edit') }
    $txtName = $w.FindName('txtName'); $cmbCat = $w.FindName('cmbCat'); $txtFile = $w.FindName('txtFile')
    $txtSilent = $w.FindName('txtSilent'); $txtDetect = $w.FindName('txtDetect'); $txtUrl = $w.FindName('txtUrl')
    $btnRemove = $w.FindName('btnRemove'); $txtPost = $w.FindName('txtPost')
    foreach ($c in (Get-Categories)) { [void]$cmbCat.Items.Add($c) }
    $res = @{ changed = $false }
    if ($isNew) {
        $btnRemove.Visibility = 'Collapsed'
        $w.FindName('pnlWinget').Visibility = 'Collapsed'
        $cmbCat.Text = (T 'cat_other')
    } else {
        $txtName.Text = [string]$app.name
        $cmbCat.Text = [string]$app.category
        $txtFile.Text = [string]$app.file
        $txtSilent.Text = [string]$app.silentArgs
        $txtDetect.Text = [string]$app.detect
        $txtUrl.Text = [string]$app.url
        $txtPost.Text = [string]$app.postCmd
        if ($app.source -eq 'winget') {
            $w.FindName('txtWinget').Text = [string]$app.wingetId
            $w.FindName('pnlUrl').Visibility = 'Collapsed'
        } else {
            $w.FindName('pnlWinget').Visibility = 'Collapsed'
        }
    }
    $w.FindName('btnBrowse').add_Click({
        $d = New-Object Microsoft.Win32.OpenFileDialog
        $d.Filter = 'Installers (*.exe;*.msi;*.msix;*.msixbundle;*.appx;*.appxbundle)|*.exe;*.msi;*.msix;*.msixbundle;*.appx;*.appxbundle|All files (*.*)|*.*'
        if ($d.ShowDialog($w)) {
            $txtFile.Text = $d.FileName
            if (-not $txtName.Text.Trim()) { $txtName.Text = [IO.Path]::GetFileNameWithoutExtension($d.FileName) }
            if (-not $txtSilent.Text.Trim()) { $txtSilent.Text = (Get-SilentDefault ([IO.Path]::GetExtension($d.FileName)) '' '') }
        }
    })
    $btnRemove.add_Click({
        if (-not (Ask ((T 'msg_confirm_remove') -f $app.name))) { return }
        try {
            $dir = Join-Path (Get-RepoDir) $app.id
            if ($app.id -and (Test-Path -LiteralPath $dir)) { Remove-Item -LiteralPath $dir -Recurse -Force }
        } catch { Write-Log ('Remove failed: ' + $_.Exception.Message) }
        $script:Apps.Remove($app)
        $script:AppById.Remove([string]$app.id)
        foreach ($s in $script:Sets) { $s.ids = @($s.ids | Where-Object { $_ -ne $app.id }) }
        Save-Apps; Save-Sets
        $res.changed = $true
        $w.Close()
    })
    $w.FindName('btnOk').add_Click({
        $name = $txtName.Text.Trim()
        if (-not $name) { Msg (T 'msg_name_required') 'Warning'; return }
        $file = $txtFile.Text.Trim()
        if ($isNew -and -not $file) { Msg (T 'msg_file_required') 'Warning'; return }
        $url = $txtUrl.Text.Trim()
        if ($url -and $url -notmatch '^(https?://|github:)[^"\s]+$') { $url = '' }
        $a = $app
        if ($isNew) {
            $a = New-App @{ name = $name; source = 'custom' }
            $a.id = New-Id $name
        }
        $a.name = $name
        $cat = $cmbCat.Text.Trim()
        if (-not $cat) { $cat = (T 'cat_other') }
        $a.category = $cat
        $a.detect = $txtDetect.Text.Trim()
        $a.postCmd = $txtPost.Text.Trim()
        if ($a.source -ne 'winget') { $a.url = $url }
        $sw = $txtSilent.Text.Trim()
        if ($sw -ne [string]$a.silentArgs) { $a.silentArgs = $sw; $a.silentCustom = $true }
        if ($file -and [IO.Path]::IsPathRooted($file) -and (Test-Path -LiteralPath $file)) {
            try {
                $dir = Join-Path (Get-RepoDir) $a.id
                Ensure-Dir $dir
                foreach ($f in @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $f.FullName -Force }
                $fn = [IO.Path]::GetFileName($file)
                Copy-Item -LiteralPath $file -Destination (Join-Path $dir $fn) -Force
                $a.file = (Join-Path $a.id $fn)
                $ver = ''
                try { $ver = [string][Diagnostics.FileVersionInfo]::GetVersionInfo($file).ProductVersion } catch { }
                if (-not $ver) { $ver = (Get-Date).ToString('yyyy-MM-dd') }
                $a.version = $ver.Trim(); $a.latest = $a.version
                $a.shaOk = ''; $a.sha256 = ''; $a.shaKey = ''; $a.shaList = ''
                if ($a.type -eq 'unsupported') { $a.type = '' }
            } catch { Msg $_.Exception.Message 'Error'; return }
        }
        if ($isNew) { Register-App $a }
        Save-Apps
        $res.changed = $true
        $w.Close()
    })
    [void]$w.ShowDialog()
    return $res.changed
}

# When the catalogue no longer knows an app's ID (renamed or moved package), find it again by name.
function Get-AppSearchName($app) {
    $n = [string]$app.name
    $n = $n -replace '\(.*?\)', ' ' -replace '\b\d+([\.\-]\d+)*\b', ' ' -replace '[^\w\+\.\- ]', ' '
    $n = ($n -replace '\s+', ' ').Trim()
    if (-not $n -and $app.wingetId) { $n = ([string]$app.wingetId).Split('.')[-1] }
    return $n
}

function Select-WingetMatch($app, $found) {
    $norm = { param($x) (([string]$x).ToLower() -replace '[^a-z0-9]', '') }
    $want = & $norm $app.name
    $wantShort = & $norm (Get-AppSearchName $app)
    $oldTail = ''
    if ($app.wingetId) { $oldTail = & $norm (([string]$app.wingetId).Split('.')[-1]) }
    $list = @($found | Where-Object { $_.id -ne $app.wingetId })
    if ($list.Count -eq 0) { return $null }
    $byName = @($list | Where-Object { (& $norm $_.name) -eq $want -or (& $norm $_.name) -eq $wantShort })
    if ($byName.Count -eq 1) { return $byName[0] }
    $pool = $list; if ($byName.Count -gt 1) { $pool = $byName }
    $byTail = @($pool | Where-Object { $t = & $norm ($_.id.Split('.')[-1]); $t -eq $oldTail -or $t -eq $wantShort })
    if ($byTail.Count -ge 1) { return $byTail[0] }
    if ($byName.Count -gt 1) { return $byName[0] }
    if ($list.Count -eq 1) { return $list[0] }
    return $null
}

# Turns a pasted winget ID, catalogue page link or winget command into a winget ID.
function ConvertTo-WingetId([string]$text) {
    $t = ([string]$text).Trim().Trim('"')
    $m = [regex]::Match($t, 'winstall\.app/apps/([\w\.\-\+]+)', 'IgnoreCase')
    if ($m.Success) { return [Uri]::UnescapeDataString($m.Groups[1].Value) }
    $m = [regex]::Match($t, 'winget\.run/pkg/([\w\-\+]+)/([\w\.\-\+]+)', 'IgnoreCase')
    if ($m.Success) { return ($m.Groups[1].Value + '.' + $m.Groups[2].Value) }
    $m = [regex]::Match($t, '--id[=\s]+"?([\w\.\-\+]+)', 'IgnoreCase')
    if ($m.Success) { return $m.Groups[1].Value }
    $m = [regex]::Match($t, '^winget\s+install\s+(?:-e\s+)?([\w\.\-\+]+)', 'IgnoreCase')
    if ($m.Success) { return $m.Groups[1].Value }
    return $t
}

function Open-WebSearch([string]$url) {
    try { [void](Start-Proc $url '' $false $null); Write-Log ('Opened in browser: ' + $url) } catch { Msg $_.Exception.Message 'Warning' }
}

function Show-AddDialog($owner) {
    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="[[add_title]]" Width="640" Height="560" MinWidth="520" MinHeight="460" WindowStartupLocation="CenterOwner"
        Background="@Bg@" Foreground="@Fg@" FontSize="13" ShowInTaskbar="False">
  <Window.Resources>@RES@</Window.Resources>
  <DockPanel Margin="14">
    <DockPanel DockPanel.Dock="Bottom" Margin="0,12,0,0">
      <Button x:Name="btnClose" DockPanel.Dock="Right" Content="[[close]]" IsCancel="True"/>
      <StackPanel>
        <TextBlock Text="[[add_custom]]" FontWeight="SemiBold"/>
        <TextBlock Text="[[add_custom_hint]]" Foreground="@Sub@" Margin="0,2,0,6"/>
        <StackPanel Orientation="Horizontal">
          <Button x:Name="btnCustom" Content="[[add_custom_btn]]"/>
          <Button x:Name="btnWebDl" Margin="6,0,0,0" ToolTip="[[tip_add_web_dl]]">
            <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE774;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="[[add_web_dl]]"/></StackPanel>
          </Button>
        </StackPanel>
      </StackPanel>
    </DockPanel>
    <TextBlock DockPanel.Dock="Top" Text="[[add_catalog]]" FontWeight="SemiBold" Margin="0,0,0,6"/>
    <DockPanel DockPanel.Dock="Top">
      <Button x:Name="btnWeb" DockPanel.Dock="Right" Margin="6,0,0,0" ToolTip="[[tip_add_web]]">
        <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE774;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="[[add_web]]"/></StackPanel>
      </Button>
      <Button x:Name="btnSearch" DockPanel.Dock="Right" Content="[[add_search]]" Margin="8,0,0,0" IsDefault="True"/>
      <TextBox x:Name="txtQ"/>
    </DockPanel>
    <TextBlock DockPanel.Dock="Top" Text="[[add_web_hint]]" Foreground="@Sub@" FontSize="12" Margin="0,4,0,0"/>
    <StackPanel DockPanel.Dock="Bottom">
      <TextBlock Text="[[add_manual]]" Margin="0,8,0,3"/>
      <TextBox x:Name="txtId"/>
      <TextBlock Text="[[add_category]]" Margin="0,8,0,3"/>
      <DockPanel>
        <Button x:Name="btnAddCat" DockPanel.Dock="Right" Content="[[add_from_catalog]]" Style="{StaticResource Primary}" Margin="8,0,0,0"/>
        <ComboBox x:Name="cmbCat" IsEditable="True"/>
      </DockPanel>
      <Border BorderBrush="@Border@" BorderThickness="0,1,0,0" Margin="0,14,0,0"/>
    </StackPanel>
    <TextBlock x:Name="txtInfo" DockPanel.Dock="Top" Text="[[add_results]]" Foreground="@Sub@" Margin="0,8,0,3"/>
    <ListBox x:Name="lstRes"/>
  </DockPanel>
</Window>
'@
    $w = New-Win $xaml $owner
    $txtQ = $w.FindName('txtQ'); $lstRes = $w.FindName('lstRes'); $txtId = $w.FindName('txtId')
    $cmbCat = $w.FindName('cmbCat'); $txtInfo = $w.FindName('txtInfo')
    foreach ($c in (Get-Categories)) { [void]$cmbCat.Items.Add($c) }
    $cmbCat.Text = (T 'cat_other')
    $res = @{ changed = $false; download = $null }
    $names = @{}
    $w.FindName('btnSearch').add_Click({
        if (-not (Test-Winget)) { Msg (T 'msg_no_winget') 'Warning'; return }
        $txtInfo.Text = (T 'add_searching')
        $w.Cursor = [System.Windows.Input.Cursors]::Wait
        $w.Dispatcher.Invoke([Action] { }, [System.Windows.Threading.DispatcherPriority]::Render)
        $lstRes.Items.Clear()
        $found = @()
        try { $found = @(Search-Winget $txtQ.Text) } catch { Write-Log ('Search failed: ' + $_.Exception.Message) }
        foreach ($f in $found) {
            $i = New-Object System.Windows.Controls.ListBoxItem
            $i.Content = ('{0}   -   {1}   ({2})' -f $f.name, $f.id, $f.version)
            $i.Tag = [string]$f.id
            $names[[string]$f.id] = [string]$f.name
            [void]$lstRes.Items.Add($i)
        }
        $w.Cursor = $null
        if ($found.Count -eq 0) { $txtInfo.Text = (T 'add_no_results') } else { $txtInfo.Text = (T 'add_results') }
    })
    $lstRes.add_SelectionChanged({ if ($lstRes.SelectedItem) { $txtId.Text = [string]$lstRes.SelectedItem.Tag } })
    $w.FindName('btnWeb').add_Click({
        $q = $txtQ.Text.Trim()
        if ($q) { Open-WebSearch ('https://winstall.app/search?q=' + [Uri]::EscapeDataString($q)) }
        else { Open-WebSearch 'https://winstall.app/apps' }
    })
    $w.FindName('btnWebDl').add_Click({
        $q = $txtQ.Text.Trim()
        if (-not $q) { $q = (T 'add_app') }
        Open-WebSearch ('https://www.bing.com/search?q=' + [Uri]::EscapeDataString($q + ' download for Windows official site'))
    })
    $txtId.add_LostFocus({
        $c = ConvertTo-WingetId $txtId.Text
        if ($c -ne $txtId.Text) { $txtId.Text = $c }
    })
    $w.FindName('btnAddCat').add_Click({
        $id = ConvertTo-WingetId $txtId.Text
        $txtId.Text = $id
        if ($id -notmatch '^[\w\.\-\+]+$' -or -not $id.Contains('.')) { Msg (T 'msg_bad_id') 'Warning'; return }
        foreach ($x in $script:Apps) { if ($x.wingetId -eq $id) { Msg (T 'msg_exists') 'Warning'; return } }
        $name = $id.Substring($id.LastIndexOf('.') + 1)
        if ($names.ContainsKey($id) -and $names[$id]) { $name = ($names[$id] -replace '\W+$', '') }
        $a = New-App @{ name = $name; source = 'winget'; wingetId = $id }
        $a.id = New-Id $id
        $cat = $cmbCat.Text.Trim()
        if ($cat) { $a.category = $cat }
        Register-App $a
        Save-Apps
        $res.changed = $true
        if (Ask (T 'msg_download_now')) { $res.download = [string]$a.id; $w.Close() }
    })
    $w.FindName('btnCustom').add_Click({
        if (Show-AppDialog $null $w) { $res.changed = $true }
    })
    [void]$txtQ.Focus()
    [void]$w.ShowDialog()
    return $res
}

function Show-Drivers($owner, [bool]$embed = $false) {
    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="[[drv_title]]" Width="960" Height="600" MinWidth="720" MinHeight="400" WindowStartupLocation="CenterOwner"
        Background="@Panel@" Foreground="@Fg@" FontSize="13" ShowInTaskbar="False">
  <Window.Resources>@RES@</Window.Resources>
  <DockPanel>
    <Border DockPanel.Dock="Top" Padding="12,8" BorderBrush="@Border@" BorderThickness="0,0,0,1">
      <DockPanel>
        <CheckBox x:Name="chkMs" DockPanel.Dock="Right" Content="[[drv_hide_ms]]" IsChecked="True" Margin="12,0,0,0" VerticalAlignment="Center"/>
        <TextBlock Text="[[drv_note]]" Foreground="@Sub@" VerticalAlignment="Center" TextWrapping="Wrap"/>
      </DockPanel>
    </Border>
    <Border DockPanel.Dock="Bottom" Padding="12,8" BorderBrush="@Border@" BorderThickness="0,1,0,0">
      <DockPanel>
        <Button x:Name="btnClose" DockPanel.Dock="Right" Content="[[close]]" IsCancel="True" Margin="6,0,0,0"/>
        <StackPanel Orientation="Horizontal">
          <Button x:Name="btnSearch" Content="[[drv_search]]" Style="{StaticResource Strong}" Margin="0,0,6,0"/>
          <Button x:Name="btnCopy" Content="[[drv_copy]]" Margin="0,0,6,0"/>
          <Button x:Name="btnDevMgr" Content="[[drv_devmgr]]"/>
        </StackPanel>
      </DockPanel>
    </Border>
    <DataGrid x:Name="gridD" AutoGenerateColumns="False" CanUserAddRows="False" CanUserDeleteRows="False"
              IsReadOnly="True" HeadersVisibility="Column" GridLinesVisibility="Horizontal" SelectionMode="Single"
              SelectionUnit="FullRow" BorderThickness="0" RowHeight="30" CanUserResizeRows="False">
      <DataGrid.Columns>
        <DataGridTextColumn Header="[[drv_col_device]]" Binding="{Binding Device}" Width="3*"/>
        <DataGridTextColumn Header="[[drv_col_class]]" Binding="{Binding Class}" Width="*"/>
        <DataGridTextColumn Header="[[drv_col_provider]]" Binding="{Binding Provider}" Width="*"/>
        <DataGridTextColumn Header="[[drv_col_version]]" Binding="{Binding Version}" Width="*" FontFamily="Consolas"/>
        <DataGridTextColumn Header="[[drv_col_date]]" Binding="{Binding Date}" Width="*" FontFamily="Consolas"/>
        <DataGridTemplateColumn Header="[[col_status]]" Width="140" SortMemberPath="Rank">
          <DataGridTemplateColumn.CellTemplate>
            <DataTemplate>
              <Border x:Name="b" CornerRadius="5" Padding="7,1,7,2" HorizontalAlignment="Left" VerticalAlignment="Center" Background="@OkBg@" BorderBrush="@OkBd@" BorderThickness="1">
                <TextBlock x:Name="t" Text="{Binding State}" FontSize="12" Foreground="@OkFg@"/>
              </Border>
              <DataTemplate.Triggers>
                <DataTrigger Binding="{Binding Kind}" Value="new"><Setter TargetName="b" Property="Background" Value="@NewBg@"/><Setter TargetName="b" Property="BorderBrush" Value="@NewBd@"/><Setter TargetName="t" Property="Foreground" Value="@NewFg@"/></DataTrigger>
                <DataTrigger Binding="{Binding Kind}" Value="err"><Setter TargetName="b" Property="Background" Value="@ErrBg@"/><Setter TargetName="b" Property="BorderBrush" Value="@ErrBd@"/><Setter TargetName="t" Property="Foreground" Value="@ErrFg@"/></DataTrigger>
              </DataTemplate.Triggers>
            </DataTemplate>
          </DataGridTemplateColumn.CellTemplate>
        </DataGridTemplateColumn>
      </DataGrid.Columns>
    </DataGrid>
  </DockPanel>
</Window>
'@
    $drvTbl = New-Object System.Data.DataTable
    foreach ($c in 'Device', 'Class', 'Provider', 'Version', 'Date', 'State', 'Kind', 'HwId') { [void]$drvTbl.Columns.Add($c, [string]) }
    [void]$drvTbl.Columns.Add('Rank', [int])
    if ($owner) { $owner.Cursor = [System.Windows.Input.Cursors]::Wait }
    try {
        $badIds = @{}
        try {
            foreach ($b in @(Get-CimInstance -ClassName Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' -ErrorAction Stop)) {
                $badIds[[string]$b.DeviceID] = 1
                $r = $drvTbl.NewRow()
                $nm = [string]$b.Name
                if (-not $nm) { $nm = [string]$b.DeviceID }
                $r['Device'] = $nm
                $r['Class'] = [string]$b.PNPClass
                $r['Provider'] = ''; $r['Version'] = ''; $r['Date'] = ''
                if ([int]$b.ConfigManagerErrorCode -eq 28) { $r['State'] = (T 'drv_missing') } else { $r['State'] = ((T 'drv_problem') -f $b.ConfigManagerErrorCode) }
                $r['Kind'] = 'err'; $r['Rank'] = 0
                $hw = ''
                if ($b.HardwareID) { $hw = [string]@($b.HardwareID)[0] }
                $r['HwId'] = $hw
                $drvTbl.Rows.Add($r)
            }
        } catch { Write-Log ('Problem-device query failed: ' + $_.Exception.Message) }
        $limit = (Get-Date).AddYears(-3)
        try {
            foreach ($d in @(Get-CimInstance -ClassName Win32_PnPSignedDriver -ErrorAction Stop)) {
                if (-not $d.DeviceName) { continue }
                if ($badIds.ContainsKey([string]$d.DeviceID)) { continue }
                $r = $drvTbl.NewRow()
                $r['Device'] = [string]$d.DeviceName
                $r['Class'] = [string]$d.DeviceClass
                $r['Provider'] = [string]$d.DriverProviderName
                $r['Version'] = [string]$d.DriverVersion
                $old = $false; $ds = ''
                if ($d.DriverDate) {
                    try { $dt = [datetime]$d.DriverDate; $ds = $dt.ToString('yyyy-MM-dd'); $old = ($dt -lt $limit) } catch { }
                }
                $r['Date'] = $ds
                if ($old -and [string]$d.DriverProviderName -ne 'Microsoft') { $r['State'] = (T 'drv_old'); $r['Kind'] = 'new'; $r['Rank'] = 1 }
                else { $r['State'] = (T 'drv_ok'); $r['Kind'] = 'ok'; $r['Rank'] = 2 }
                $r['HwId'] = [string]$d.HardWareID
                $drvTbl.Rows.Add($r)
            }
        } catch { Write-Log ('Driver query failed: ' + $_.Exception.Message) }
    } finally { if ($owner) { $owner.Cursor = $null } }
    $drvWin = New-Win $xaml $owner
    $drvGridD = $drvWin.FindName('gridD'); $drvChkMs = $drvWin.FindName('chkMs')
    $drvTbl.DefaultView.Sort = 'Rank ASC, Device ASC'
    $drvTbl.DefaultView.RowFilter = "Provider <> 'Microsoft' OR Kind = 'err'"
    $drvGridD.ItemsSource = $drvTbl.DefaultView
    $drvApplyFilter = {
        if ($drvChkMs.IsChecked) { $drvTbl.DefaultView.RowFilter = "Provider <> 'Microsoft' OR Kind = 'err'" } else { $drvTbl.DefaultView.RowFilter = '' }
    }
    $drvChkMs.add_Checked($drvApplyFilter)
    $drvChkMs.add_Unchecked($drvApplyFilter)
    $drvWin.FindName('btnSearch').add_Click({
        $rv = $drvGridD.SelectedItem
        if (-not $rv) { Msg (T 'drv_pick'); return }
        $hw = [string]$rv['HwId']
        $term = [string]$rv['Device']
        $m = [regex]::Match($hw, '(VEN_[0-9A-Fa-f]{4}&DEV_[0-9A-Fa-f]{4}|VID_[0-9A-Fa-f]{4}&PID_[0-9A-Fa-f]{4})')
        if ($m.Success) { $term = $m.Value } elseif ($hw) { $term = $hw }
        $q = 'site:driveridentifier.com "' + $term + '"'
        $url = 'https://www.google.com/search?q=' + [Uri]::EscapeDataString($q)
        try { [void](Start-Proc $url '' $false $null) } catch { Msg $_.Exception.Message 'Warning' }
    })
    $drvWin.FindName('btnCopy').add_Click({
        $rv = $drvGridD.SelectedItem
        if (-not $rv) { Msg (T 'drv_pick'); return }
        $hw = [string]$rv['HwId']
        if (-not $hw) { $hw = [string]$rv['Device'] }
        try { [System.Windows.Clipboard]::SetText($hw) } catch { }
    })
    $drvWin.FindName('btnDevMgr').add_Click({
        try { [void](Start-Proc 'mmc.exe' 'devmgmt.msc' $false $null) } catch { }
    })
    if ($embed) {
        foreach ($lv in @(Get-Variable -Scope Local)) {
            if ($lv.Name -like 'drv*' -or (@() -contains $lv.Name)) { Set-Variable -Scope Script -Name $lv.Name -Value $lv.Value }
        }
        try { $drvWin.FindName('btnClose').Visibility = 'Collapsed' } catch { }
        return
    }
    [void]$drvWin.ShowDialog()
}

function Show-UsbDialog($owner) {
    $r = $Root.TrimEnd('\')
    $drives = @()
    foreach ($d in [IO.DriveInfo]::GetDrives()) {
        try {
            if (-not $d.IsReady) { continue }
            if ($d.DriveType -ne 'Removable' -and $d.DriveType -ne 'Fixed') { continue }
            if ($d.Name.TrimEnd('\') -eq ([string]$env:SystemDrive).TrimEnd('\')) { continue }
            if ($d.Name.TrimEnd('\') -eq $r) { continue }
            $drives += $d
        } catch { }
    }
    if ($drives.Count -eq 0) { Msg (T 'usb_none') 'Warning'; return '' }
    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="[[usb_title]]" Width="440" SizeToContent="Height" ResizeMode="NoResize" WindowStartupLocation="CenterOwner"
        Background="@Bg@" Foreground="@Fg@" FontSize="13" ShowInTaskbar="False">
  <Window.Resources>@RES@</Window.Resources>
  <StackPanel Margin="14">
    <TextBlock Text="[[usb_pick]]" Margin="0,0,0,3"/>
    <ComboBox x:Name="cmb"/>
    <TextBlock Text="[[usb_note]]" Foreground="@Sub@" FontSize="12" Margin="0,8,0,0" TextWrapping="Wrap"/>
    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0">
      <Button x:Name="btnCancel" Content="[[cancel]]" Margin="0,0,8,0" IsCancel="True"/>
      <Button x:Name="btnOk" Content="[[usb_copy]]" Style="{StaticResource Primary}" IsDefault="True"/>
    </StackPanel>
  </StackPanel>
</Window>
'@
    $w = New-Win $xaml $owner
    $cmb = $w.FindName('cmb')
    $pairs = New-Object System.Collections.ArrayList
    foreach ($d in $drives) {
        $label = '{0}  {1}  ({2} free)' -f $d.Name, $d.VolumeLabel, (Format-Size ([double]$d.AvailableFreeSpace))
        [void]$pairs.Add(@($d.Name, $label))
    }
    Fill-Combo $cmb $pairs $drives[0].Name
    $res = @{ drive = '' }
    $w.FindName('btnOk').add_Click({ $res.drive = (Get-ComboValue $cmb); $w.Close() })
    [void]$w.ShowDialog()
    return $res.drive
}

function Start-UsbJob([string]$drive) {
    if (-not $drive) { return }
    $need = 0
    try {
        $tmp = (Join-Path $Root 'Data\tmp')
        foreach ($f in @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force -ErrorAction SilentlyContinue)) {
            if (-not $f.FullName.StartsWith($tmp, [StringComparison]::OrdinalIgnoreCase)) { $need += [double]$f.Length }
        }
        $free = [double](New-Object IO.DriveInfo($drive)).AvailableFreeSpace
        if ($need + 20MB -gt $free) { Msg ((T 'usb_space') -f $drive, (Format-Size $need), (Format-Size $free)) 'Warning'; return }
    } catch { Write-Log ('Space check failed: ' + $_.Exception.Message) }
    Save-Apps; Save-Sets; Save-Settings
    $script:UsbState = @{ drive = $drive; fail = $null; exe = $false }
    $script:Override = @{}
    $script:Queue.Clear()
    [void]$script:Queue.Add(@{ Kind = 'usbcopy'; Drive = $drive })
    [void]$script:Queue.Add(@{ Kind = 'usbexe'; Drive = $drive })
    Write-Log ("Copy to USB started: $drive")
    Begin-Job 'usb' 2
}

function Set-ClassicMenu([bool]$on) {
    if ([Environment]::OSVersion.Version.Build -lt 22000) { Msg (T 'menu_not11'); return }
    $ids = @('{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}', '{51668040-5e31-4023-bbe3-149163bd80f1}')
    foreach ($id in $ids) {
        $key = 'HKCU\Software\Classes\CLSID\' + $id
        if ($on) { $a = 'add "' + $key + '\InprocServer32" /ve /f' } else { $a = 'delete "' + $key + '" /f' }
        try {
            $p = Start-Proc 'reg.exe' $a $true $null
            if ($p) { [void]$p.WaitForExit(10000) }
        } catch { Write-Log ('Registry change failed: ' + $_.Exception.Message) }
    }
    Write-Log ("Classic right-click menu set to: $on")
    if ($on) { Msg (T 'menu_done_on') } else { Msg (T 'menu_done_off') }
}

function Get-RegValue([string]$path, [string]$name) {
    try { return (Get-ItemProperty -Path $path -Name $name -ErrorAction Stop).$name } catch { return $null }
}

$script:BloatNames = @('Microsoft.BingNews', 'Microsoft.BingWeather', 'Microsoft.GetHelp', 'Microsoft.Getstarted', 'Microsoft.MicrosoftSolitaireCollection',
    'Microsoft.WindowsFeedbackHub', 'Microsoft.ZuneMusic', 'Microsoft.ZuneVideo', 'Microsoft.MicrosoftOfficeHub', 'Clipchamp.Clipchamp')

# Every tweak lists exactly what it runs (apply and undo), and how to tell whether it is already applied.
$script:Tweaks = @(
    @{ id = 'telemetry'; glyph = 0xE72E; cat = 'tw_cat_privacy'; risk = 'low'; win11 = $false
       apply = @'
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection" /v AllowTelemetry /t REG_DWORD /d 0 /f
sc.exe config DiagTrack start= disabled
sc.exe stop DiagTrack
'@
       undo = @'
reg delete "HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection" /v AllowTelemetry /f
sc.exe config DiagTrack start= auto
sc.exe start DiagTrack
'@
       detect = { (Get-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry') -eq 0 } },
    @{ id = 'dark'; glyph = 0xE708; cat = 'tw_cat_look'; risk = 'low'; win11 = $false
       apply = @'
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" /v AppsUseLightTheme /t REG_DWORD /d 0 /f
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" /v SystemUsesLightTheme /t REG_DWORD /d 0 /f
'@
       undo = @'
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" /v AppsUseLightTheme /t REG_DWORD /d 1 /f
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" /v SystemUsesLightTheme /t REG_DWORD /d 1 /f
'@
       detect = { (Get-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'AppsUseLightTheme') -eq 0 } },
    @{ id = 'menu'; glyph = 0xE700; cat = 'tw_cat_look'; risk = 'low'; win11 = $true
       apply = @'
reg add "HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32" /ve /f
reg add "HKCU\Software\Classes\CLSID\{51668040-5e31-4023-bbe3-149163bd80f1}\InprocServer32" /ve /f
'@
       undo = @'
reg delete "HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}" /f
reg delete "HKCU\Software\Classes\CLSID\{51668040-5e31-4023-bbe3-149163bd80f1}" /f
'@
       detect = { Test-Path -LiteralPath 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' } },
    @{ id = 'ext'; glyph = 0xE8A5; cat = 'tw_cat_system'; risk = 'low'; win11 = $false
       apply = @'
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v HideFileExt /t REG_DWORD /d 0 /f
'@
       undo = @'
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v HideFileExt /t REG_DWORD /d 1 /f
'@
       detect = { (Get-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'HideFileExt') -eq 0 } },
    @{ id = 'bloat'; glyph = 0xE74D; cat = 'tw_cat_system'; risk = 'medium'; win11 = $false
       apply = @'
$names = 'Microsoft.BingNews','Microsoft.BingWeather','Microsoft.GetHelp','Microsoft.Getstarted','Microsoft.MicrosoftSolitaireCollection','Microsoft.WindowsFeedbackHub','Microsoft.ZuneMusic','Microsoft.ZuneVideo','Microsoft.MicrosoftOfficeHub','Clipchamp.Clipchamp'
foreach ($n in $names) { Get-AppxPackage -Name $n | Remove-AppxPackage -ErrorAction SilentlyContinue }
'@
       undo = ''
       detect = {
           $have = @(Get-AppxPackage | ForEach-Object { $_.Name })
           $left = @($script:BloatNames | Where-Object { $have -contains $_ })
           ($left.Count -eq 0)
       } },
    @{ id = 'power'; glyph = 0xE945; cat = 'tw_cat_power'; risk = 'low'; win11 = $false
       apply = @'
$o = powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61
if ("$o" -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') { powercfg -setactive $Matches[1] }
'@
       undo = @'
powercfg -setactive 381b4222-f694-41f0-9685-ff5bb260df2e
'@
       detect = { ("$(powercfg /getactivescheme)" -match 'Ultimate') } },
    @{ id = 'hiber'; glyph = 0xE7E8; cat = 'tw_cat_power'; risk = 'low'; win11 = $false
       apply = @'
powercfg /h off
'@
       undo = @'
powercfg /h on
'@
       detect = { (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' 'HibernateEnabled') -eq 0 } }
)

$script:FixRan = @{}
$script:WgRefreshed = $false
$script:Tweaks += @(
    @{ id = 'sfc'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'low'; win11 = $false; fix = $true; undo = ''
       apply = @'
sfc /scannow
'@ },
    @{ id = 'dism'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'low'; win11 = $false; fix = $true; undo = ''
       apply = @'
DISM /Online /Cleanup-Image /RestoreHealth
'@ },
    @{ id = 'chkdsk'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'low'; win11 = $false; fix = $true; undo = ''
       apply = @'
chkdsk %SystemDrive% /scan
'@ },
    @{ id = 'dnsflush'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'low'; win11 = $false; fix = $true; undo = ''
       apply = @'
ipconfig /flushdns
ipconfig /registerdns
'@ },
    @{ id = 'netreset'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'medium'; win11 = $false; fix = $true; undo = ''
       apply = @'
ipconfig /flushdns
netsh winsock reset
netsh int ip reset
'@ },
    @{ id = 'spooler'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'low'; win11 = $false; fix = $true; undo = ''
       apply = @'
net stop spooler
del /Q /F /S "%SystemRoot%\System32\spool\PRINTERS\*.*"
net start spooler
'@ },
    @{ id = 'wureset'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'medium'; win11 = $false; fix = $true; undo = ''
       apply = @'
net stop wuauserv
net stop bits
net stop cryptsvc
if exist "%SystemRoot%\SoftwareDistribution.old" rmdir /S /Q "%SystemRoot%\SoftwareDistribution.old"
ren "%SystemRoot%\SoftwareDistribution" SoftwareDistribution.old
if exist "%SystemRoot%\System32\catroot2.old" rmdir /S /Q "%SystemRoot%\System32\catroot2.old"
ren "%SystemRoot%\System32\catroot2" catroot2.old
net start cryptsvc
net start bits
net start wuauserv
'@ },
    @{ id = 'tempclean'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'low'; win11 = $false; fix = $true; undo = ''
       apply = @'
del /Q /F /S "%TEMP%\*" >nul 2>nul
del /Q /F /S "%SystemRoot%\Temp\*" >nul 2>nul
echo Temporary files deleted.
'@ },
    @{ id = 'iconcache'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'low'; win11 = $false; fix = $true; undo = ''
       apply = @'
taskkill /F /IM explorer.exe
del /A /Q /F "%LocalAppData%\IconCache.db" 2>nul
del /A /Q /F "%LocalAppData%\Microsoft\Windows\Explorer\iconcache_*.db" 2>nul
start explorer.exe
'@ },
    @{ id = 'netfx3'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'low'; win11 = $false; fix = $true; undo = ''
       apply = @'
DISM /Online /Enable-Feature /FeatureName:NetFx3 /All /NoRestart
'@ },
    @{ id = 'timesync'; glyph = 0xE90F; cat = 'tw_cat_fix'; risk = 'low'; win11 = $false; fix = $true; undo = ''
       apply = @'
net start w32time
w32tm /resync /force
'@ }
)

function Start-Fix($list) {
    $list = @($list)
    if ($list.Count -eq 0) { return }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('@echo off')
    [void]$sb.AppendLine('chcp 65001 >nul')
    [void]$sb.AppendLine('title USB App Installer - PC fixes')
    foreach ($t in $list) {
        [void]$sb.AppendLine('echo.')
        [void]$sb.AppendLine('echo ===== ' + ((T ('tw_' + $t.id + '_name')) -replace '[&|<>^%()]', ' ') + ' =====')
        foreach ($ln in (([string]$t.apply) -split "`r?`n")) { if ($ln.Trim()) { [void]$sb.AppendLine('echo ^> ' + ($ln -replace '([&|<>^])', '^$1' -replace '%', '%%')); [void]$sb.AppendLine($ln) } }
        $script:FixRan[[string]$t.id] = $true
        Write-Log ("PC fix '" + $t.id + "' started")
    }
    [void]$sb.AppendLine('echo.')
    [void]$sb.AppendLine('echo ===== ' + ((T 'fix_all_done') -replace '[&|<>^%()]', ' ') + ' =====')
    Ensure-Dir $TmpDir
    $f = Join-Path $TmpDir 'pcfix.cmd'
    [IO.File]::WriteAllText($f, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
    Start-Process -FilePath (Join-Path $env:WINDIR 'System32\cmd.exe') -ArgumentList ('/k ""' + $f + '""')
}

function Invoke-TweakScript([string]$text) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $sb = [scriptblock]::Create($text)
        $out = (& $sb 2>&1 | Out-String)
        return @{ ok = $true; out = $out }
    } catch {
        return @{ ok = $false; out = $_.Exception.Message }
    } finally { $ErrorActionPreference = $old }
}

function Show-Tweaks($owner, [bool]$embed = $false) {
    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="[[tweaks_title]]" Width="1040" Height="620" MinWidth="820" MinHeight="440" WindowStartupLocation="CenterOwner"
        Background="@Panel@" Foreground="@Fg@" FontSize="13" ShowInTaskbar="False">
  <Window.Resources>@RES@</Window.Resources>
  <DockPanel>
    <Border DockPanel.Dock="Bottom" Padding="12,9" BorderBrush="@Border@" BorderThickness="0,1,0,0">
      <DockPanel>
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
          <Button x:Name="btnClose" Content="[[close]]" IsCancel="True" Margin="6,0,0,0"/>
          <Button x:Name="btnApplySel" Content="[[tw_apply_sel]]" Style="{StaticResource Strong}" Margin="8,0,0,0" MinWidth="170"/>
        </StackPanel>
        <TextBlock x:Name="twStatus" Foreground="@Sub@" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
      </DockPanel>
    </Border>
    <Grid>
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="*"/>
        <ColumnDefinition Width="310"/>
      </Grid.ColumnDefinitions>
      <Border Grid.Column="1" BorderBrush="@Border@" BorderThickness="1,0,0,0">
        <ScrollViewer VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="16,14">
            <TextBlock x:Name="twEmpty" Text="[[tw_pick]]" Foreground="@Sub@" TextWrapping="Wrap"/>
            <StackPanel x:Name="twBody" Visibility="Collapsed">
              <TextBlock x:Name="twName" FontSize="18" FontWeight="SemiBold" TextWrapping="Wrap"/>
              <TextBlock Text="[[tw_type]]" Foreground="@Sub@" Margin="0,2,0,12"/>
              <TextBlock x:Name="twDesc" TextWrapping="Wrap" Margin="0,0,0,12"/>
              <StackPanel Orientation="Horizontal" Margin="0,0,0,4">
                <TextBlock Text="[[tw_category]]" Foreground="@Sub@" Margin="0,0,6,0"/>
                <TextBlock x:Name="twCat"/>
              </StackPanel>
              <StackPanel Orientation="Horizontal" Margin="0,0,0,12">
                <TextBlock Text="[[tw_risk]]" Foreground="@Sub@" Margin="0,0,6,0"/>
                <TextBlock x:Name="twRisk" FontWeight="SemiBold"/>
              </StackPanel>
              <TextBlock Text="[[tw_script]]" Foreground="@Sub@" FontSize="12" Margin="0,0,0,4"/>
              <Border BorderBrush="@Border@" BorderThickness="1" CornerRadius="5" Background="@Card@" Padding="9,6" Margin="0,0,0,12">
                <TextBlock x:Name="twScript" FontFamily="Consolas" FontSize="11.5" TextWrapping="Wrap"/>
              </Border>
              <Button x:Name="btnApply" Content="[[tw_apply]]" Style="{StaticResource Primary}" Margin="0,0,0,6"/>
              <Button x:Name="btnUndo" Content="[[tw_undo]]" Margin="0,0,0,6" ToolTipService.ShowOnDisabled="True"/>
              <Button x:Name="btnView" Content="[[tw_view]]"/>
            </StackPanel>
          </StackPanel>
        </ScrollViewer>
      </Border>
      <DataGrid Grid.Column="0" x:Name="gridT" AutoGenerateColumns="False" CanUserAddRows="False" CanUserDeleteRows="False"
                IsReadOnly="True" HeadersVisibility="Column" GridLinesVisibility="Horizontal" SelectionMode="Single"
                SelectionUnit="FullRow" BorderThickness="0" RowHeight="38" CanUserResizeRows="False">
        <DataGrid.Columns>
          <DataGridTemplateColumn Width="40" CanUserResize="False">
            <DataGridTemplateColumn.CellTemplate>
              <DataTemplate>
                <CheckBox IsChecked="{Binding Sel, Mode=TwoWay, UpdateSourceTrigger=PropertyChanged}" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0" Padding="0"/>
              </DataTemplate>
            </DataGridTemplateColumn.CellTemplate>
          </DataGridTemplateColumn>
          <DataGridTemplateColumn Header="[[tw_col_name]]" Width="5*" SortMemberPath="Name">
            <DataGridTemplateColumn.CellTemplate>
              <DataTemplate>
                <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                  <TextBlock Text="{Binding Glyph}" FontFamily="Segoe MDL2 Assets" FontSize="15" Foreground="@Accent@" Width="26" VerticalAlignment="Center"/>
                  <TextBlock Text="{Binding Name}" FontWeight="Medium" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                </StackPanel>
              </DataTemplate>
            </DataGridTemplateColumn.CellTemplate>
          </DataGridTemplateColumn>
          <DataGridTextColumn Header="[[tw_col_desc]]" Binding="{Binding Desc}" Width="6*" Foreground="@Sub@"/>
          <DataGridTemplateColumn Header="[[col_status]]" Width="130" SortMemberPath="State">
            <DataGridTemplateColumn.CellTemplate>
              <DataTemplate>
                <Border x:Name="b" CornerRadius="5" Padding="7,1,7,2" HorizontalAlignment="Left" VerticalAlignment="Center" Background="@NoneBg@" BorderBrush="@NoneBd@" BorderThickness="1">
                  <TextBlock x:Name="t" Text="{Binding State}" FontSize="12" Foreground="@NoneFg@"/>
                </Border>
                <DataTemplate.Triggers>
                  <DataTrigger Binding="{Binding Kind}" Value="ok"><Setter TargetName="b" Property="Background" Value="@OkBg@"/><Setter TargetName="b" Property="BorderBrush" Value="@OkBd@"/><Setter TargetName="t" Property="Foreground" Value="@OkFg@"/></DataTrigger>
                </DataTemplate.Triggers>
              </DataTemplate>
            </DataGridTemplateColumn.CellTemplate>
          </DataGridTemplateColumn>
        </DataGrid.Columns>
      </DataGrid>
    </Grid>
  </DockPanel>
</Window>
'@
    $twIsWin11 = ([Environment]::OSVersion.Version.Build -ge 22000)
    $twTbl = New-Object System.Data.DataTable
    [void]$twTbl.Columns.Add('Sel', [bool])
    foreach ($c in 'Id', 'Glyph', 'Name', 'Desc', 'State', 'Kind') { [void]$twTbl.Columns.Add($c, [string]) }
    $twById = @{}
    foreach ($t in $script:Tweaks) { $twById[[string]$t.id] = $t }

    $twRefresh = {
        foreach ($r in $twTbl.Rows) {
            $t = $twById[[string]$r['Id']]
            if ($t.win11 -and -not $twIsWin11) { $r['State'] = (T 'tw_na'); $r['Kind'] = 'na'; continue }
            if ($t.fix) {
                if ($script:FixRan[[string]$t.id]) { $r['State'] = (T 'fix_started'); $r['Kind'] = 'ok' } else { $r['State'] = (T 'fix_ready'); $r['Kind'] = 'none' }
                continue
            }
            $on = $false
            try { $on = [bool](& $t.detect) } catch { $on = $false }
            if ($on) { $r['State'] = (T 'tw_applied'); $r['Kind'] = 'ok' } else { $r['State'] = (T 'tw_not'); $r['Kind'] = 'none' }
        }
    }
    foreach ($t in $script:Tweaks) {
        $r = $twTbl.NewRow()
        $r['Sel'] = $false
        $r['Id'] = [string]$t.id
        $r['Glyph'] = [string][char]$t.glyph
        $r['Name'] = (T ('tw_' + $t.id + '_name'))
        $r['Desc'] = (T ('tw_' + $t.id + '_desc'))
        $r['State'] = ''; $r['Kind'] = 'none'
        $twTbl.Rows.Add($r)
    }
    if ($owner) { $owner.Cursor = [System.Windows.Input.Cursors]::Wait }
    try { & $twRefresh } finally { if ($owner) { $owner.Cursor = $null } }

    $twWin = New-Win $xaml $owner
    $twGridT = $twWin.FindName('gridT'); $twEmpty = $twWin.FindName('twEmpty'); $twBody = $twWin.FindName('twBody')
    $twName = $twWin.FindName('twName'); $twDesc = $twWin.FindName('twDesc'); $twCat = $twWin.FindName('twCat'); $twRisk = $twWin.FindName('twRisk')
    $twScript = $twWin.FindName('twScript'); $twBtnApply = $twWin.FindName('btnApply'); $twBtnUndo = $twWin.FindName('btnUndo'); $twStatus = $twWin.FindName('twStatus')
    $twGridT.ItemsSource = $twTbl.DefaultView
    $twBc = New-Object System.Windows.Media.BrushConverter

    $twCurrent = { 
        $rv = $twGridT.SelectedItem
        if ($rv) { return $twById[[string]$rv['Id']] }
        return $null
    }
    $twShowSel = {
        $t = & $twCurrent
        if (-not $t) { $twEmpty.Visibility = 'Visible'; $twBody.Visibility = 'Collapsed'; return }
        $twEmpty.Visibility = 'Collapsed'; $twBody.Visibility = 'Visible'
        $twName.Text = (T ('tw_' + $t.id + '_name'))
        $twDesc.Text = (T ('tw_' + $t.id + '_desc'))
        $twCat.Text = (T $t.cat)
        if ($t.risk -eq 'medium') { $twRisk.Text = (T 'tw_risk_medium'); $twRisk.Foreground = $twBc.ConvertFromString($script:Theme.NewFg) }
        else { $twRisk.Text = (T 'tw_risk_low'); $twRisk.Foreground = $twBc.ConvertFromString($script:Theme.OkFg) }
        $twScript.Text = ([string]$t.apply).Trim()
        $avail = -not ($t.win11 -and -not $twIsWin11)
        $twBtnApply.IsEnabled = $avail
        $twBtnUndo.IsEnabled = $avail -and [bool]$t.undo
        if ($t.undo) { $twBtnUndo.ToolTip = $null } else { $twBtnUndo.ToolTip = (T 'tw_no_undo') }
    }
    $twRun = { param($t, [bool]$undo)
        if ($t.fix) { if (-not $undo) { Start-Fix @($t) }; return }
        $text = [string]$t.apply
        if ($undo) { $text = [string]$t.undo }
        if (-not $text) { return }
        $res = Invoke-TweakScript $text
        $what = 'applied'
        if ($undo) { $what = 'undone' }
        Write-Log ("Tweak '$($t.id)' $what. ok=$($res.ok). " + (([string]$res.out) -replace '\s+', ' ').Trim())
    }
    $twGridT.add_SelectionChanged({ & $twShowSel })
    $twBtnApply.add_Click({
        $t = & $twCurrent
        if (-not $t) { return }
        $ck = 'tw_confirm'
        if ($t.fix) { $ck = 'fix_confirm' }
        if (-not (Ask (T $ck))) { return }
        $twWin.Cursor = [System.Windows.Input.Cursors]::Wait
        try { & $twRun $t $false; & $twRefresh } finally { $twWin.Cursor = $null }
        if ($t.fix) { $twStatus.Text = (T 'fix_running') } else { $twStatus.Text = (T 'tw_done') }
    })
    $twBtnUndo.add_Click({
        $t = & $twCurrent
        if (-not $t -or -not $t.undo) { return }
        if (-not (Ask (T 'tw_confirm_undo'))) { return }
        $twWin.Cursor = [System.Windows.Input.Cursors]::Wait
        try { & $twRun $t $true; & $twRefresh } finally { $twWin.Cursor = $null }
        $twStatus.Text = (T 'tw_done')
    })
    $twWin.FindName('btnView').add_Click({
        $t = & $twCurrent
        if (-not $t) { return }
        $f = Join-Path $TmpDir ('tweak-' + $t.id + '.txt')
        $undoText = [string]$t.undo
        if (-not $undoText) { $undoText = '# ' + (T 'tw_no_undo') }
        $body = "# " + (T ('tw_' + $t.id + '_name')) + "`r`n`r`n# --- " + (T 'tw_apply') + " ---`r`n" + ([string]$t.apply).Trim() + "`r`n`r`n# --- " + (T 'tw_undo') + " ---`r`n" + $undoText.Trim() + "`r`n"
        try { Write-Text $f $body; [void](Start-Proc 'notepad.exe' ('"' + $f + '"') $false $null) } catch { }
    })
    $twWin.FindName('btnApplySel').add_Click({
        $list = @()
        foreach ($r in $twTbl.Rows) {
            if ($r['Sel'] -eq $true) {
                $t = $twById[[string]$r['Id']]
                if ($t -and -not ($t.win11 -and -not $twIsWin11)) { $list += $t }
            }
        }
        if ($list.Count -eq 0) { Msg (T 'tw_none_sel'); return }
        if (-not (Ask ((T 'tw_confirm_many') -f $list.Count))) { return }
        $twWin.Cursor = [System.Windows.Input.Cursors]::Wait
        try {
            $fixes = @()
            foreach ($t in $list) { if ($t.fix) { $fixes += $t } else { & $twRun $t $false } }
            if ($fixes.Count -gt 0) { Start-Fix $fixes }
            & $twRefresh
            foreach ($r in $twTbl.Rows) { $r['Sel'] = $false }
        } finally { $twWin.Cursor = $null }
        $twStatus.Text = (T 'tw_done')
    })
    if ($embed) {
        foreach ($lv in @(Get-Variable -Scope Local)) {
            if ($lv.Name -like 'tw*' -or (@() -contains $lv.Name)) { Set-Variable -Scope Script -Name $lv.Name -Value $lv.Value }
        }
        try {
            $cb = $twWin.FindName('btnClose')
            $cb.Content = (T 'back_apps')
            $cb.IsCancel = $false
            $cb.add_Click({ Hide-SysView })
        } catch { }
        return
    }
    [void]$twWin.ShowDialog()
}

function Show-Settings($owner) {
    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="[[set_title]]" Width="760" Height="600" MinWidth="640" MinHeight="420" WindowStartupLocation="CenterOwner"
        Background="@Bg@" Foreground="@Fg@" FontSize="13" ShowInTaskbar="False">
  <Window.Resources>@RES@</Window.Resources>
  <DockPanel>
    <Border DockPanel.Dock="Bottom" BorderBrush="@Border@" BorderThickness="0,1,0,0" Padding="14,10">
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
        <Button x:Name="btnCancel" Content="[[cancel]]" Margin="0,0,8,0" IsCancel="True"/>
        <Button x:Name="btnOk" Content="[[save]]" Style="{StaticResource Primary}"/>
      </StackPanel>
    </Border>
    <Grid>
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="180"/>
        <ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>
      <Border Grid.Column="0" Background="@Bg@" BorderBrush="@Border@" BorderThickness="0,0,1,0">
        <ListBox x:Name="lstSec" BorderThickness="0" Background="Transparent" ItemContainerStyle="{StaticResource Nav}" Margin="0,10,0,0" ScrollViewer.HorizontalScrollBarVisibility="Disabled"/>
      </Border>
      <ScrollViewer Grid.Column="1" VerticalScrollBarVisibility="Auto">
        <Grid Margin="20,16">
          <StackPanel x:Name="sec_install" Visibility="Collapsed">
            <TextBlock Text="[[sec_install]]" FontWeight="SemiBold" FontSize="17" Margin="0,0,0,12"/>
        <CheckBox x:Name="chkSilent" Content="[[s_silent]]"/>
        <TextBlock Text="[[s_if_installed]]" Margin="0,6,0,3"/>
        <ComboBox x:Name="cmbInstalled"/>
        <TextBlock Text="[[s_on_fail]]" Margin="0,8,0,3"/>
        <ComboBox x:Name="cmbFail"/>
        <CheckBox x:Name="chkRestore" Content="[[s_restore]]" Margin="0,8,0,4"/>
        <CheckBox x:Name="chkPost" Content="[[s_runpost]]"/>
        <TextBlock Text="[[s_after]]" Margin="0,6,0,3"/>
        <ComboBox x:Name="cmbAfter"/>
          </StackPanel>
          <StackPanel x:Name="sec_repo" Visibility="Collapsed">
            <TextBlock Text="[[sec_repo]]" FontWeight="SemiBold" FontSize="17" Margin="0,0,0,12"/>
        <TextBlock Text="[[s_repo_path]]" Margin="0,0,0,3" TextWrapping="Wrap"/>
        <DockPanel>
          <Button x:Name="btnRepo" DockPanel.Dock="Right" Content="[[f_browse]]" Margin="8,0,0,0"/>
          <TextBox x:Name="txtRepoPath"/>
        </DockPanel>
        <TextBlock Text="[[s_arch]]" Margin="0,8,0,3"/>
        <ComboBox x:Name="cmbArch"/>
        <TextBlock Text="[[s_locale]]" Margin="0,8,0,3" TextWrapping="Wrap"/>
        <TextBox x:Name="txtLocale"/>
        <CheckBox x:Name="chkBackup" Content="[[s_backup]]" Margin="0,8,0,4"/>
        <CheckBox x:Name="chkAuto" Content="[[s_autocheck]]"/>
          </StackPanel>
          <StackPanel x:Name="sec_look" Visibility="Collapsed">
            <TextBlock Text="[[sec_look]]" FontWeight="SemiBold" FontSize="17" Margin="0,0,0,12"/>
        <TextBlock Text="[[s_theme]]" Margin="0,0,0,3"/>
        <ComboBox x:Name="cmbTheme"/>
        <TextBlock Text="[[s_lang]]" Margin="0,8,0,3"/>
        <ComboBox x:Name="cmbLang"/>
        <TextBlock Text="[[s_accent]]" Margin="0,8,0,3"/>
        <ComboBox x:Name="cmbAccent"/>
          </StackPanel>
          <StackPanel x:Name="sec_sets" Visibility="Collapsed">
            <TextBlock Text="[[sec_sets]]" FontWeight="SemiBold" FontSize="17" Margin="0,0,0,12"/>
        <DockPanel>
          <StackPanel DockPanel.Dock="Right" Margin="8,0,0,0">
            <Button x:Name="btnSetRename" Content="[[s_rename]]" Margin="0,0,0,6"/>
            <Button x:Name="btnSetDelete" Content="[[s_delete]]"/>
          </StackPanel>
          <ListBox x:Name="lstSets2" Height="90"/>
        </DockPanel>
        <TextBlock Text="[[s_cat_rename]]" Margin="0,8,0,3"/>
        <DockPanel>
          <Button x:Name="btnCatRename" DockPanel.Dock="Right" Content="[[s_rename]]" Margin="8,0,0,0"/>
          <ComboBox x:Name="cmbCatR"/>
        </DockPanel>
          </StackPanel>
          <StackPanel x:Name="sec_other" Visibility="Collapsed">
            <TextBlock Text="[[sec_other]]" FontWeight="SemiBold" FontSize="17" Margin="0,0,0,12"/>
        <CheckBox x:Name="chkLog" Content="[[s_log]]"/>
        <CheckBox x:Name="chkHide" Content="[[s_hide]]"/>
        <StackPanel Orientation="Horizontal" Margin="0,8,0,0">
          <Button x:Name="btnOpenLog" Content="[[s_open_log]]" Margin="0,0,8,0"/>
          <Button x:Name="btnExport" Content="[[s_export]]" Margin="0,0,8,0"/>
          <Button x:Name="btnImport" Content="[[s_import]]"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" Margin="0,8,0,0">
          <Button x:Name="btnUsb" Content="[[s_usb]]" Margin="0,0,8,0"/>
          <Button x:Name="btnAppUpd" Content="[[upd_btn]]"/>
        </StackPanel>
          </StackPanel>
          <StackPanel x:Name="sec_tweaks" Visibility="Collapsed">
            <TextBlock Text="[[sec_tweaks]]" FontWeight="SemiBold" FontSize="17" Margin="0,0,0,12"/>
        <StackPanel Orientation="Horizontal">
          <Button x:Name="btnMenu10" Content="[[menu10]]" Margin="0,0,8,0"/>
          <Button x:Name="btnMenu11" Content="[[menu11]]"/>
        </StackPanel>
          </StackPanel>
        </Grid>
      </ScrollViewer>
    </Grid>
  </DockPanel>
</Window>
'@
    $w = New-Win $xaml $owner
    $s = $script:S
    $chkSilent = $w.FindName('chkSilent'); $cmbInstalled = $w.FindName('cmbInstalled'); $cmbFail = $w.FindName('cmbFail')
    $chkRestore = $w.FindName('chkRestore'); $cmbAfter = $w.FindName('cmbAfter'); $txtRepoPath = $w.FindName('txtRepoPath')
    $cmbArch = $w.FindName('cmbArch'); $txtLocale = $w.FindName('txtLocale'); $chkBackup = $w.FindName('chkBackup')
    $chkAuto = $w.FindName('chkAuto'); $cmbTheme = $w.FindName('cmbTheme'); $cmbLang = $w.FindName('cmbLang')
    $lstSets2 = $w.FindName('lstSets2'); $cmbCatR = $w.FindName('cmbCatR'); $chkLog = $w.FindName('chkLog')
    $chkSilent.IsChecked = $s.silent; $chkRestore.IsChecked = $s.restorePoint; $chkBackup.IsChecked = $s.keepBackup
    $chkAuto.IsChecked = $s.autoCheck; $chkLog.IsChecked = $s.logFile
    $chkPost = $w.FindName('chkPost'); $chkPost.IsChecked = $s.runPost
    $chkHide = $w.FindName('chkHide'); $chkHide.IsChecked = $s.hideFiles
    $txtRepoPath.Text = [string]$s.repoPath; $txtLocale.Text = [string]$s.locale
    Fill-Combo $cmbInstalled @(@('skip', (T 's_skip')), @('reinstall', (T 's_reinstall'))) $s.ifInstalled
    Fill-Combo $cmbFail @(@('continue', (T 's_continue')), @('stop', (T 's_stop'))) $s.onFail
    Fill-Combo $cmbAfter @(@('nothing', (T 's_after_nothing')), @('summary', (T 's_after_summary')), @('restart', (T 's_after_restart'))) $s.afterFinish
    Fill-Combo $cmbArch @(@('x64', 'x64 (64-bit)'), @('x86', 'x86 (32-bit)'), @('arm64', 'ARM64')) $s.arch
    Fill-Combo $cmbTheme @(@('slate', (T 's_slate')), @('dark', (T 's_dark')), @('light', (T 's_light'))) $s.theme
    $cmbAccent = $w.FindName('cmbAccent')
    Fill-Combo $cmbAccent @(@('blue', (T 'acc_blue')), @('green', (T 'acc_green')), @('purple', (T 'acc_purple')), @('orange', (T 'acc_orange'))) $s.accent
    $lstSec = $w.FindName('lstSec')
    $secNames = @('sec_install', 'sec_repo', 'sec_look', 'sec_sets', 'sec_other', 'sec_tweaks')
    $secGlyphs = @{ sec_install = 0xE768; sec_repo = 0xE8B7; sec_look = 0xE790; sec_sets = 0xE8A4; sec_other = 0xE713; sec_tweaks = 0xE90F }
    foreach ($sn in $secNames) {
        if (-not $w.FindName($sn)) { continue }
        $lab = (T $sn)
        if ($sn -eq 'sec_tweaks') { $lab = (T 'tweaks_title') }
        [void]$lstSec.Items.Add((New-NavItem $lab '' $sn ([string][char]$secGlyphs[$sn]) ''))
    }
    $lstSec.add_SelectionChanged({
        foreach ($sn in $secNames) {
            $pnl = $w.FindName($sn)
            if (-not $pnl) { continue }
            if ($lstSec.SelectedItem -and [string]$lstSec.SelectedItem.Tag -eq $sn) { $pnl.Visibility = 'Visible' } else { $pnl.Visibility = 'Collapsed' }
        }
    })
    $lstSec.SelectedIndex = 0
    $langs = New-Object System.Collections.ArrayList
    [void]$langs.Add(@('en', 'English'))
    $ld = Join-Path $AppDir 'lang'
    if (Test-Path -LiteralPath $ld) {
        foreach ($f in @(Get-ChildItem -LiteralPath $ld -Filter '*.json' -File)) {
            $code = $f.BaseName
            $label = $code
            try {
                $lj = (Read-Text $f.FullName) | ConvertFrom-Json
                if ($lj.PSObject.Properties['lang_name']) { $label = [string]$lj.lang_name }
            } catch { }
            if ($code -ne 'en') { [void]$langs.Add(@($code, $label)) }
        }
    }
    Fill-Combo $cmbLang $langs $s.lang
    foreach ($x in $script:Sets) { [void]$lstSets2.Items.Add([string]$x.name) }
    foreach ($c in (Get-Categories)) { [void]$cmbCatR.Items.Add($c) }
    $res = @{ changed = $false }

    $w.FindName('btnRepo').add_Click({
        $d = New-Object System.Windows.Forms.FolderBrowserDialog
        if ($d.ShowDialog() -eq 'OK') { $txtRepoPath.Text = $d.SelectedPath }
    })
    $w.FindName('btnSetRename').add_Click({
        $ix = $lstSets2.SelectedIndex
        if ($ix -lt 0) { return }
        $n = Show-Input (T 'msg_new_name') ([string]$script:Sets[$ix].name) $w
        if (-not $n) { return }
        $script:Sets[$ix].name = $n
        $lstSets2.Items[$ix] = $n
        Save-Sets; $res.changed = $true
    })
    $w.FindName('btnSetDelete').add_Click({
        $ix = $lstSets2.SelectedIndex
        if ($ix -lt 0) { return }
        $script:Sets.RemoveAt($ix)
        $lstSets2.Items.RemoveAt($ix)
        Save-Sets; $res.changed = $true
    })
    $w.FindName('btnCatRename').add_Click({
        $old = [string]$cmbCatR.SelectedItem
        if (-not $old) { return }
        $n = Show-Input (T 'msg_new_name') $old $w
        if (-not $n -or $n -eq $old) { return }
        foreach ($a in $script:Apps) { if ($a.category -eq $old) { $a.category = $n } }
        Save-Apps
        $cmbCatR.Items.Clear()
        foreach ($c in (Get-Categories)) { [void]$cmbCatR.Items.Add($c) }
        $res.changed = $true
    })
    $w.FindName('btnMenu10').add_Click({ Set-ClassicMenu $true })
    $w.FindName('btnMenu11').add_Click({ Set-ClassicMenu $false })
    $w.FindName('btnUsb').add_Click({
        $r = $Root.TrimEnd('\')
        if ([IO.Path]::GetPathRoot($Root).TrimEnd('\') -eq $r) { Msg (T 'usb_self'); return }
        $d = Show-UsbDialog $w
        if ($d) { $script:PendingUsb = $d; $res.changed = $true; $w.Close() }
    })
    $w.FindName('btnAppUpd').add_Click({ $w.Close(); Start-AppUpdateCheck $false })
    $w.FindName('btnOpenLog').add_Click({
        $lp = Join-Path $DataDir 'log.txt'
        if (Test-Path -LiteralPath $lp) { [void](Start-Proc 'notepad.exe' ('"' + $lp + '"') $false $null) }
    })
    $w.FindName('btnExport').add_Click({
        $d = New-Object Microsoft.Win32.SaveFileDialog
        $d.Filter = 'App list (*.json)|*.json'
        $d.FileName = 'app-list.json'
        if ($d.ShowDialog($w)) {
            $out = @()
            foreach ($a in $script:Apps) {
                $out += [ordered]@{ name = $a.name; category = $a.category; source = $a.source; wingetId = $a.wingetId; url = $a.url; detect = $a.detect; silentArgs = $a.silentArgs; silentCustom = $a.silentCustom; postCmd = $a.postCmd }
            }
            $json = '[]'
            if ($out.Count -gt 0) { $json = ConvertTo-Json -InputObject @($out) -Depth 4 }
            Write-Text $d.FileName $json
            Msg (T 'msg_exported')
        }
    })
    $w.FindName('btnImport').add_Click({
        $d = New-Object Microsoft.Win32.OpenFileDialog
        $d.Filter = 'App list (*.json)|*.json'
        if (-not $d.ShowDialog($w)) { return }
        $n = 0
        try {
            $o = (Read-Text $d.FileName) | ConvertFrom-Json
            $pc = 0
            foreach ($x in @($o)) { if ($x -and $x.PSObject.Properties['postCmd'] -and $x.postCmd) { $pc++ } }
            $keepPost = $false
            if ($pc -gt 0) { $keepPost = (Ask ((T 'msg_import_post') -f $pc)) }
            foreach ($x in @($o)) {
                if (-not $x) { continue }
                $a = New-App $x
                if (-not $a.name) { continue }
                if (-not $keepPost) { $a.postCmd = '' }
                $a.file = ''; $a.version = ''; $a.latest = ''; $a.type = ''
                if ($a.source -eq 'winget') {
                    if ($a.wingetId -notmatch '^[\w\.\-\+]+$') { continue }
                    $dup = $false
                    foreach ($e in $script:Apps) { if ($e.wingetId -eq $a.wingetId) { $dup = $true } }
                    if ($dup) { continue }
                } else {
                    $a.source = 'custom'; $a.wingetId = ''
                    if ($a.url -notmatch '^https?://[^"\s]+$') { $a.url = '' }
                    $dup = $false
                    foreach ($e in $script:Apps) { if ($e.name -eq $a.name) { $dup = $true } }
                    if ($dup) { continue }
                }
                $a.id = New-Id $a.name
                Register-App $a
                $n++
            }
        } catch { Msg (T 'msg_bad_file') 'Warning'; return }
        Save-Apps
        $res.changed = $true
        Msg ((T 'msg_imported') -f $n)
    })
    $w.FindName('btnOk').add_Click({
        $oldTheme = $s.theme; $oldLang = $s.lang; $oldAccent = $s.accent
        $s.silent = [bool]$chkSilent.IsChecked
        $s.restorePoint = [bool]$chkRestore.IsChecked
        $s.runPost = [bool]$chkPost.IsChecked
        $s.hideFiles = [bool]$chkHide.IsChecked
        $s.keepBackup = [bool]$chkBackup.IsChecked
        $s.autoCheck = [bool]$chkAuto.IsChecked
        $s.logFile = [bool]$chkLog.IsChecked
        $s.ifInstalled = Get-ComboValue $cmbInstalled
        $s.onFail = Get-ComboValue $cmbFail
        $s.afterFinish = Get-ComboValue $cmbAfter
        $s.arch = Get-ComboValue $cmbArch
        $s.theme = Get-ComboValue $cmbTheme
        $s.accent = Get-ComboValue $cmbAccent
        $s.lang = Get-ComboValue $cmbLang
        $s.locale = $txtLocale.Text.Trim()
        $rp = $txtRepoPath.Text.Trim()
        if (-not $rp) { $rp = 'Repo' }
        $s.repoPath = $rp
        Save-Settings
        try { Ensure-Dir (Get-RepoDir) } catch { }
        Set-HelperVisibility
        $res.changed = $true
        if ($oldTheme -ne $s.theme -or $oldLang -ne $s.lang -or $oldAccent -ne $s.accent) { Msg (T 'msg_restart_needed') }
        $w.Close()
    })
    [void]$w.ShowDialog()
    return $res.changed
}

# ---------------------------------------------------------------- app self-update (from GitHub releases)
function Start-AppUpdateCheck([bool]$quiet) {
    if ($script:AppUpdProc) { return }
    if (-not (Test-Net)) { if (-not $quiet) { Msg (T 'msg_no_net') 'Warning' }; return }
    $out = Join-Path $TmpDir 'app-update.json'
    if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Force -ErrorAction SilentlyContinue }
    $ps = @'
$ErrorActionPreference = 'Stop'
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $wc = New-Object Net.WebClient
    $wc.Headers.Add('User-Agent', 'USB-App-Installer')
    $wc.Headers.Add('Accept', 'application/vnd.github+json')
    $j = $wc.DownloadString('https://api.github.com/repos/@REPO@/releases/latest')
    [IO.File]::WriteAllText('@OUT@', $j)
} catch { [IO.File]::WriteAllText('@OUT@', ('{"error":' + (ConvertTo-Json ([string]$_.Exception.Message)) + '}')) }
'@
    $ps = $ps.Replace('@REPO@', $UpdateRepo).Replace('@OUT@', $out.Replace("'", "''"))
    $cmd = '-NoProfile -ExecutionPolicy Bypass -EncodedCommand ' + [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($ps))
    $script:AppUpdOut = $out
    $script:AppUpdQuiet = $quiet
    $script:AppUpdProc = Start-Proc 'powershell.exe' $cmd $true $null
}

function Complete-AppUpdateCheck {
    $p = $script:AppUpdProc
    if (-not $p -or -not $p.HasExited) { return }
    if ($script:JobRunning) { return }          # ask after the current task
    $script:AppUpdProc = $null
    $quiet = $script:AppUpdQuiet
    $j = $null
    try { $j = (Read-Text $script:AppUpdOut) | ConvertFrom-Json } catch { }
    if (-not $j -or $j.error -or -not $j.tag_name) {
        $why = 'no answer'
        if ($j -and $j.error) { $why = [string]$j.error }
        Write-Log ('App update check failed: ' + $why)
        if (-not $quiet) { Msg ((T 'upd_fail') -f $why) 'Warning' }
        return
    }
    $tag = [string]$j.tag_name
    $ver = $tag -replace '^[vV]', ''
    $cmp = Compare-Ver $ver $AppVersion
    Write-Log ('App update check: latest ' + $ver + ', running ' + $AppVersion)
    if ($null -ne $cmp -and $cmp -gt 0) {
        if (Ask (((T 'upd_q') -f $ver, $AppVersion) + "`r`n`r`n" + (T 'upd_q2'))) { Start-AppSelfUpdate $tag $ver }
    } elseif (-not $quiet) { Msg ((T 'upd_none') -f $AppVersion) }
}

function Start-AppSelfUpdate([string]$tag, [string]$ver) {
    if ($script:JobRunning) { Msg (T 'upd_busy'); return }
    $upd = @'
param([string]$Root, [string]$Tag, [string]$Repo, [int]$WaitPid, [string]$Ver)
$ErrorActionPreference = 'Stop'
$log = Join-Path $Root 'Data\log.txt'
function L([string]$t) { try { [IO.File]::AppendAllText($log, (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  Self-update: ' + $t + "`r`n") } catch { } }
$work = Join-Path $env:TEMP ('uai-upd-' + [guid]::NewGuid().ToString('N'))
try {
    try { Wait-Process -Id $WaitPid -Timeout 30 -ErrorAction SilentlyContinue } catch { }
    Start-Sleep -Milliseconds 500
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    [void](New-Item -ItemType Directory -Path $work -Force)
    $zip = Join-Path $work 'src.zip'
    L ('downloading ' + $Tag)
    $wc = New-Object Net.WebClient
    $wc.Headers.Add('User-Agent', 'USB-App-Installer')
    $wc.DownloadFile(('https://github.com/' + $Repo + '/archive/refs/tags/' + $Tag + '.zip'), $zip)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $x = Join-Path $work 'x'
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $x)
    $src = Get-ChildItem -LiteralPath $x -Directory | Select-Object -First 1
    if (-not $src -or -not (Test-Path -LiteralPath (Join-Path $src.FullName 'App\Installer.ps1'))) { throw 'The update package does not contain the app files.' }
    $bak = Join-Path $Root 'Data\tmp\app-backup'
    if (Test-Path -LiteralPath $bak) { Remove-Item -LiteralPath $bak -Recurse -Force }
    Copy-Item -LiteralPath (Join-Path $Root 'App') -Destination $bak -Recurse -Force
    foreach ($d in 'App', 'Linux') {
        $s = Join-Path $src.FullName $d
        if (Test-Path -LiteralPath $s) {
            $t = Join-Path $Root $d
            if (-not (Test-Path -LiteralPath $t)) { [void](New-Item -ItemType Directory -Path $t -Force) }
            Copy-Item -Path (Join-Path $s '*') -Destination $t -Recurse -Force
        }
    }
    foreach ($f in 'Start.cmd', 'Start-Debug.cmd', 'README.txt', 'autorun.inf', 'USB App Installer for Linux.sh', 'Make-Exe.cmd') {
        $s = Join-Path $src.FullName $f
        if (Test-Path -LiteralPath $s) { Copy-Item -LiteralPath $s -Destination (Join-Path $Root $f) -Force }
    }
    [IO.File]::WriteAllText((Join-Path $Root 'Data\update-ok.txt'), $Ver)
    L ('updated to ' + $Ver)
} catch {
    L ('failed: ' + $_.Exception.Message)
    try { [IO.File]::WriteAllText((Join-Path $Root 'Data\update-error.txt'), $_.Exception.Message) } catch { }
} finally {
    try { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue } catch { }
    Start-Process powershell.exe -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "' + (Join-Path $Root 'App\Run.ps1') + '"')
}
'@
    $f = Join-Path $TmpDir 'self-update.ps1'
    Write-Text $f $upd
    Write-Log ('Starting self-update to ' + $ver)
    try { $script:Mutex.ReleaseMutex() } catch { }
    $a = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Root "{1}" -Tag "{2}" -Repo "{3}" -WaitPid {4} -Ver "{5}"' -f $f, $Root.TrimEnd('\'), $tag, $UpdateRepo, $PID, $ver
    Start-Process powershell.exe -ArgumentList $a -WindowStyle Hidden
    $script:Win.Close()
}

function Show-UpdateResult {
    $ok = Join-Path $DataDir 'update-ok.txt'
    $bad = Join-Path $DataDir 'update-error.txt'
    if (Test-Path -LiteralPath $ok) { $v = (Read-Text $ok).Trim(); Remove-Item -LiteralPath $ok -Force -ErrorAction SilentlyContinue; Msg ((T 'upd_done') -f $v) }
    if (Test-Path -LiteralPath $bad) { $e = (Read-Text $bad).Trim(); Remove-Item -LiteralPath $bad -Force -ErrorAction SilentlyContinue; Msg ((T 'upd_failed') -f $e) 'Warning' }
}

# ---------------------------------------------------------------- quick language switch
function Get-LangCodes {
    $codes = @('en')
    try {
        foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $AppDir 'lang') -Filter '*.json' -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
            if ($codes -notcontains $f.BaseName) { $codes += $f.BaseName }
        }
    } catch { }
    return , $codes
}

function Switch-Language {
    if ($script:JobRunning) { Msg (T 'msg_lang_busy'); return }
    $codes = Get-LangCodes
    $cur = [string]$script:S.lang; if (-not $cur) { $cur = 'en' }
    $i = [array]::IndexOf($codes, $cur)
    $next = $codes[($i + 1) % $codes.Count]
    $script:S.lang = $next
    try { Save-Settings } catch { }
    Write-Log ('Language switched to ' + $next + ', restarting the app')
    # start a fresh copy in the new language, then close this one
    try { $script:Mutex.ReleaseMutex() } catch { }
    $target = Join-Path $AppDir 'Run.ps1'
    if (-not (Test-Path -LiteralPath $target)) { $target = $ScriptPath }
    Start-Process powershell.exe -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "{0}"' -f $target)
    $script:Win.Close()
}

# ---------------------------------------------------------------- cleaner (App\Cleaner.ps1)
$CleanerFile = Join-Path $AppDir 'Cleaner.ps1'
if (Test-Path -LiteralPath $CleanerFile) {
    try { . $CleanerFile } catch { Write-Log ('Cleaner could not be loaded: ' + $_.Exception.Message) }
}

# ---------------------------------------------------------------- main window
$MainXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="1240" Height="800" MinWidth="1040" MinHeight="540" WindowStartupLocation="CenterScreen"
        Background="@Panel@" Foreground="@Fg@" FontSize="13" UseLayoutRounding="True">
  <WindowChrome.WindowChrome>
    <WindowChrome CaptionHeight="34" ResizeBorderThickness="6" GlassFrameThickness="1" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </WindowChrome.WindowChrome>
  <Window.Resources>@RES@</Window.Resources>
  <DockPanel x:Name="rootDock">
    <Border DockPanel.Dock="Top" Height="34" Background="@Bg@" BorderBrush="@Border@" BorderThickness="0,0,0,1">
      <Border.Resources>
        <Style x:Key="Cap" TargetType="Button">
          <Setter Property="Width" Value="46"/>
          <Setter Property="Foreground" Value="@Sub@"/>
          <Setter Property="Focusable" Value="False"/>
          <Setter Property="Template">
            <Setter.Value>
              <ControlTemplate TargetType="Button">
                <Border x:Name="bd" Background="Transparent">
                  <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <ControlTemplate.Triggers>
                  <Trigger Property="IsMouseOver" Value="True">
                    <Setter TargetName="bd" Property="Background" Value="@Hover@"/>
                    <Setter Property="Foreground" Value="@Fg@"/>
                  </Trigger>
                </ControlTemplate.Triggers>
              </ControlTemplate>
            </Setter.Value>
          </Setter>
        </Style>
        <Style x:Key="CapClose" TargetType="Button">
          <Setter Property="Width" Value="46"/>
          <Setter Property="Foreground" Value="@Sub@"/>
          <Setter Property="Focusable" Value="False"/>
          <Setter Property="Template">
            <Setter.Value>
              <ControlTemplate TargetType="Button">
                <Border x:Name="bd" Background="Transparent">
                  <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <ControlTemplate.Triggers>
                  <Trigger Property="IsMouseOver" Value="True">
                    <Setter TargetName="bd" Property="Background" Value="#E81123"/>
                    <Setter Property="Foreground" Value="#FFFFFF"/>
                  </Trigger>
                </ControlTemplate.Triggers>
              </ControlTemplate>
            </Setter.Value>
          </Setter>
        </Style>
      </Border.Resources>
      <DockPanel>
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
          <Button x:Name="capMin" Style="{StaticResource Cap}" WindowChrome.IsHitTestVisibleInChrome="True"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE921;" FontSize="10"/></Button>
          <Button x:Name="capMax" Style="{StaticResource Cap}" WindowChrome.IsHitTestVisibleInChrome="True"><TextBlock x:Name="capMaxGlyph" FontFamily="Segoe MDL2 Assets" Text="&#xE922;" FontSize="10"/></Button>
          <Button x:Name="capClose" Style="{StaticResource CapClose}" WindowChrome.IsHitTestVisibleInChrome="True"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE8BB;" FontSize="10"/></Button>
        </StackPanel>
        <StackPanel Orientation="Horizontal" Margin="12,0,0,0" VerticalAlignment="Center">
          <Border Width="18" Height="18" CornerRadius="4" Background="@Accent@" Margin="0,0,9,0">
            <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE896;" FontSize="10" Foreground="#FFFFFF" HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <TextBlock x:Name="capTitle" FontWeight="SemiBold" FontSize="12.5" VerticalAlignment="Center"/>
          <TextBlock x:Name="capVer" Foreground="@Sub@" FontSize="12.5" Margin="6,0,0,0" VerticalAlignment="Center"/>
          <Border CornerRadius="5" Background="@Sel@" BorderBrush="@K1Bd@" BorderThickness="1" Padding="8,2" Margin="12,0,0,0" VerticalAlignment="Center">
            <TextBlock Text="[[suite]]" Foreground="@Accent@" FontSize="11" FontWeight="SemiBold"/>
          </Border>
        </StackPanel>
      </DockPanel>
    </Border>
  <Grid>
    <Grid.ColumnDefinitions>
      <ColumnDefinition Width="224"/>
      <ColumnDefinition Width="*"/>
    </Grid.ColumnDefinitions>
    <Border Grid.Column="0" BorderBrush="@Border@" BorderThickness="0,0,1,0">
      <Border.Background>
        <LinearGradientBrush StartPoint="0,0" EndPoint="0.6,1">
          <GradientStop Color="@BgHi@" Offset="0"/>
          <GradientStop Color="@Bg@" Offset="0.55"/>
        </LinearGradientBrush>
      </Border.Background>
      <DockPanel>
        <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="16,16,12,12">
          <Border Width="38" Height="38" CornerRadius="10" Margin="0,0,12,0">
            <Border.Background>
              <LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="@CtaBg@" Offset="0"/><GradientStop Color="@CtaBg2@" Offset="1"/></LinearGradientBrush>
            </Border.Background>
            <Border.Effect><DropShadowEffect Color="@Accent@" BlurRadius="14" ShadowDepth="0" Opacity="@GlowOp@"/></Border.Effect>
            <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE896;" FontSize="18" Foreground="#FFFFFF" HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <StackPanel VerticalAlignment="Center">
            <TextBlock x:Name="txtBrand" FontWeight="SemiBold" FontSize="15"/>
            <TextBlock x:Name="txtVer" Foreground="@Sub@" FontSize="11"/>
          </StackPanel>
        </StackPanel>
        <StackPanel DockPanel.Dock="Bottom" Margin="16,8,16,14">
          <TextBlock x:Name="txtDisk" Foreground="@Sub@" FontSize="11" TextTrimming="CharacterEllipsis" Margin="0,0,0,5"/>
          <ProgressBar x:Name="barDisk" Height="4" Minimum="0" Maximum="100"/>
        </StackPanel>
        <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel Margin="0,0,0,12">
            <DockPanel Margin="18,6,12,5">
              <Button x:Name="btnReset" DockPanel.Dock="Right" Content="[[reset]]" Style="{StaticResource Link}" FontSize="11" ToolTip="[[tip_reset]]"/>
              <TextBlock Text="[[categories_cap]]" Foreground="@Sub@" FontSize="11" FontWeight="SemiBold" VerticalAlignment="Center"/>
            </DockPanel>
            <ListBox x:Name="lstCats" BorderThickness="0" Background="Transparent" ItemContainerStyle="{StaticResource Nav}" ScrollViewer.HorizontalScrollBarVisibility="Disabled" ScrollViewer.VerticalScrollBarVisibility="Disabled"/>
            <Border Height="1" Background="@Border@" Margin="16,14,16,0"/>
            <DockPanel Margin="18,14,12,5">
              <Button x:Name="btnNewSet" DockPanel.Dock="Right" Content="[[set_new]]" Style="{StaticResource Link}" FontSize="11" ToolTip="[[tip_set_new]]"/>
              <TextBlock Text="[[saved_sets]]" Foreground="@Fg@" FontSize="12.5" FontWeight="SemiBold" VerticalAlignment="Center"/>
            </DockPanel>
            <ListBox x:Name="lstSets" BorderThickness="0" Background="Transparent" ItemContainerStyle="{StaticResource Nav}" ScrollViewer.HorizontalScrollBarVisibility="Disabled" ScrollViewer.VerticalScrollBarVisibility="Disabled"/>
            <TextBlock x:Name="txtSetsEmpty" Text="[[sets_empty]]" Foreground="@Sub@" FontSize="12" TextWrapping="Wrap" Margin="18,2,14,0"/>
          </StackPanel>
        </ScrollViewer>
      </DockPanel>
    </Border>
    <DockPanel Grid.Column="1">
      <Border DockPanel.Dock="Top" Padding="12,12,12,10">
        <UniformGrid Rows="1" Columns="4">
          <Border x:Name="cardUsb" Cursor="Hand" ToolTip="[[tip_card]]" BorderBrush="@Border@" BorderThickness="1" CornerRadius="10" Padding="12,10" Margin="0,0,8,0" Background="@Card@">
            <DockPanel>
              <Grid DockPanel.Dock="Left" Margin="0,0,12,0">
                <Border Width="38" Height="38" CornerRadius="8" Background="@K1Bg@" BorderBrush="@K1Bd@" BorderThickness="1">
                  <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE88E;" FontSize="17" Foreground="@K1Fg@" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
              </Grid>
              <StackPanel VerticalAlignment="Center">
                <TextBlock Text="[[stat_usb]]" Foreground="@Sub@" FontSize="12"/>
                <TextBlock x:Name="stUsb" FontSize="18" FontWeight="SemiBold" Margin="0,1,0,0"/>
              </StackPanel>
            </DockPanel>
          </Border>
          <Border x:Name="cardUpd" Cursor="Hand" ToolTip="[[tip_card]]" BorderBrush="@Border@" BorderThickness="1" CornerRadius="10" Padding="12,10" Margin="0,0,8,0" Background="@Card@">
            <DockPanel>
              <Grid DockPanel.Dock="Left" Margin="0,0,12,0">
                <Border Width="38" Height="38" CornerRadius="8" Background="@K2Bg@" BorderBrush="@K2Bd@" BorderThickness="1">
                  <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE72C;" FontSize="17" Foreground="@K2Fg@" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <Border x:Name="badgeUpd" Visibility="Collapsed" MinWidth="18" Height="18" CornerRadius="9" Background="@K2Fg@" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,-6,-6,0" Padding="4,0">
                  <TextBlock x:Name="badgeUpdText" FontSize="10" FontWeight="Bold" Foreground="#11151C" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
              </Grid>
              <StackPanel VerticalAlignment="Center">
                <TextBlock Text="[[stat_upd]]" Foreground="@Sub@" FontSize="12"/>
                <TextBlock x:Name="stUpd" FontSize="18" FontWeight="SemiBold" Margin="0,1,0,0" Foreground="@K2Fg@"/>
              </StackPanel>
            </DockPanel>
          </Border>
          <Border x:Name="cardPc" Cursor="Hand" ToolTip="[[tip_card]]" BorderBrush="@Border@" BorderThickness="1" CornerRadius="10" Padding="12,10" Margin="0,0,8,0" Background="@Card@">
            <DockPanel>
              <Grid DockPanel.Dock="Left" Margin="0,0,12,0">
                <Border Width="38" Height="38" CornerRadius="8" Background="@K3Bg@" BorderBrush="@K3Bd@" BorderThickness="1">
                  <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE7F4;" FontSize="17" Foreground="@K3Fg@" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
              </Grid>
              <StackPanel VerticalAlignment="Center">
                <TextBlock Text="[[stat_pc]]" Foreground="@Sub@" FontSize="12"/>
                <TextBlock x:Name="stPc" FontSize="18" FontWeight="SemiBold" Margin="0,1,0,0"/>
              </StackPanel>
            </DockPanel>
          </Border>
          <Border BorderBrush="@Border@" BorderThickness="1" CornerRadius="10" Padding="12,10" Margin="0,0,0,0" Background="@Card@">
            <DockPanel>
              <Grid DockPanel.Dock="Left" Margin="0,0,12,0">
                <Border Width="38" Height="38" CornerRadius="8" Background="@K4Bg@" BorderBrush="@K4Bd@" BorderThickness="1">
                  <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE8B7;" FontSize="17" Foreground="@K4Fg@" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
              </Grid>
              <StackPanel VerticalAlignment="Center">
                <TextBlock Text="[[stat_repo]]" Foreground="@Sub@" FontSize="12"/>
                <TextBlock x:Name="stRepo" FontSize="18" FontWeight="SemiBold" Margin="0,1,0,0"/>
              </StackPanel>
            </DockPanel>
          </Border>
        </UniformGrid>
      </Border>
      <Border DockPanel.Dock="Top" Padding="10,8" BorderBrush="@Border@" BorderThickness="0,0,0,1">
        <DockPanel>
          <Button x:Name="btnSettings" DockPanel.Dock="Right" Margin="6,0,0,0" ToolTip="[[settings]]">
            <TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE713;" VerticalAlignment="Center"/>
          </Button>
          <Button x:Name="btnLang" DockPanel.Dock="Right" Margin="6,0,0,0" ToolTip="[[tip_lang]]">
            <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE774;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock x:Name="txtLang" Text="EN" FontWeight="SemiBold"/></StackPanel>
          </Button>
          <Grid DockPanel.Dock="Right" Width="250">
            <TextBox x:Name="txtSearch" ToolTip="[[filter]]"/>
            <TextBlock x:Name="txtSearchPh" Text="[[search_ph]]" Foreground="@Sub@" IsHitTestVisible="False" VerticalAlignment="Center" Margin="9,0,0,0"/>
          </Grid>
          <TextBlock DockPanel.Dock="Right" FontFamily="Segoe MDL2 Assets" Text="&#xE721;" VerticalAlignment="Center" Margin="0,0,8,0" Foreground="@Sub@"/>
          <WrapPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="0,-2,8,-2">
            <Button x:Name="btnUpdate" Margin="0,2,6,2" ToolTip="[[tip_download]]">
              <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE72C;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="[[update_repo]]"/></StackPanel>
            </Button>
            <Button x:Name="btnCheck" Margin="0,2,6,2" ToolTip="[[tip_check]]" Visibility="Collapsed">
              <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE72C;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="[[check_updates]]"/></StackPanel>
            </Button>
            <Button x:Name="btnAdd" Margin="0,2,6,2">
              <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE710;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="[[add_app]]"/></StackPanel>
            </Button>
            <Button x:Name="btnEdit" Margin="0,2,6,2">
              <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE70F;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="[[edit_app]]"/></StackPanel>
            </Button>
            <Border Width="1" Background="@Border@" Margin="4,7,10,7"/>
            <Button x:Name="btnDrivers" Margin="0,2,6,2" ToolTip="[[tip_drivers]]">
              <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE772;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="[[drivers]]"/></StackPanel>
            </Button>
            <Button x:Name="btnTweaks" Margin="0,2,6,2" ToolTip="[[tip_tweaks]]">
              <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE771;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="[[tweaks]]"/></StackPanel>
            </Button>
            <Button x:Name="btnCleaner" Margin="0,2,6,2" ToolTip="[[tip_cleaner]]">
              <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE74D;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="[[cleaner]]"/></StackPanel>
            </Button>
            <Button x:Name="btnLinux" Margin="0,2,6,2" ToolTip="[[tip_linux]]">
              <StackPanel Orientation="Horizontal"><TextBlock FontFamily="Segoe MDL2 Assets" Text="&#xE896;" VerticalAlignment="Center" Margin="0,0,6,0"/><TextBlock Text="[[linux_btn]]"/></StackPanel>
            </Button>
          </WrapPanel>
        </DockPanel>
      </Border>
      <Border x:Name="filterBar" DockPanel.Dock="Top" Visibility="Collapsed" Padding="14,5" Background="@Sel@" BorderBrush="@Border@" BorderThickness="0,0,0,1">
        <DockPanel>
          <Button x:Name="btnClearFilter" DockPanel.Dock="Right" Content="[[flt_clear]]" Style="{StaticResource Link}"/>
          <Button x:Name="btnUpdInst" DockPanel.Dock="Right" Visibility="Collapsed" Margin="0,0,10,0" Padding="10,3"/>
          <Button x:Name="btnUpdDl" DockPanel.Dock="Right" Visibility="Collapsed" Margin="0,0,6,0" Padding="10,3"/>
          <Ellipse DockPanel.Dock="Left" Width="6" Height="6" Fill="@Accent@" VerticalAlignment="Center" Margin="0,0,8,0"/>
          <TextBlock x:Name="txtFilter" Foreground="@Accent@" FontSize="12" VerticalAlignment="Center"/>
        </DockPanel>
      </Border>
      <Border DockPanel.Dock="Bottom" Padding="10,4" Background="@Bg@" BorderBrush="@Border@" BorderThickness="0,1,0,0">
        <DockPanel>
          <Ellipse x:Name="dotNet" DockPanel.Dock="Right" Width="8" Height="8" Margin="7,0,0,0" VerticalAlignment="Center" Fill="@NoneFg@"/>
          <TextBlock x:Name="txtNet" DockPanel.Dock="Right" Foreground="@Sub@" FontSize="12"/>
          <TextBlock x:Name="txtRepo" DockPanel.Dock="Left" Foreground="@Sub@" FontSize="12" FontFamily="Consolas" TextTrimming="CharacterEllipsis" MaxWidth="620" VerticalAlignment="Center"/>
          <Button x:Name="btnCopyRepo" DockPanel.Dock="Left" Content="[[copy]]" Style="{StaticResource Link}" Margin="6,0,0,0"/>
          <TextBlock/>
        </DockPanel>
      </Border>
      <Border x:Name="actionBar" DockPanel.Dock="Bottom" Padding="10,8" BorderBrush="@Border@" BorderThickness="0,1,0,0">
        <StackPanel>
          <DockPanel>
            <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
              <Button x:Name="btnSelAll" Content="[[select_all]]" Margin="6,0,0,0"/>
              <Button x:Name="btnSaveSet" Content="[[save_set]]" Margin="6,0,0,0"/>
              <Button x:Name="btnStop" Content="[[stop]]" Margin="6,0,0,0" Visibility="Collapsed"/>
              <Button x:Name="btnInstall" Content="[[install_sel]]" ToolTip="[[tip_install]]" ToolTipService.ShowOnDisabled="True" Style="{StaticResource Strong}" Margin="6,0,0,0" MinWidth="140"/>
            </StackPanel>
            <TextBlock x:Name="txtStatus" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Foreground="@Sub@"/>
          </DockPanel>
          <ProgressBar x:Name="bar" Height="4" Margin="0,8,0,0" Minimum="0" Maximum="100"/>
        </StackPanel>
      </Border>
      <Grid>
      <Grid x:Name="sysHost" Visibility="Collapsed" Panel.ZIndex="5" Background="@Panel@">
        <Grid.RowDefinitions>
          <RowDefinition Height="2*" MinHeight="150"/>
          <RowDefinition Height="3*" MinHeight="200"/>
        </Grid.RowDefinitions>
        <DockPanel Grid.Row="0">
          <TextBlock x:Name="sysDrvTitle" DockPanel.Dock="Top" Foreground="@Accent@" FontSize="14" FontWeight="SemiBold" Margin="14,10,0,2"/>
          <ContentControl x:Name="sysDrv" Focusable="False"/>
        </DockPanel>
        <DockPanel Grid.Row="1">
          <Border DockPanel.Dock="Top" Height="1" Background="@Border@"/>
          <TextBlock x:Name="sysTwTitle" DockPanel.Dock="Top" Foreground="@Accent@" FontSize="14" FontWeight="SemiBold" Margin="14,10,0,6"/>
          <ContentControl x:Name="sysTw" Focusable="False"/>
        </DockPanel>
      </Grid>
      <Grid>
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="*"/>
        <ColumnDefinition Width="280"/>
      </Grid.ColumnDefinitions>
      <Border x:Name="insPane" Grid.Column="1" Background="@Panel@" BorderBrush="@Border@" BorderThickness="1,0,0,0">
        <ScrollViewer VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="16,14">
            <TextBlock x:Name="insEmpty" Text="[[ins_empty]]" Foreground="@Sub@" TextWrapping="Wrap"/>
            <StackPanel x:Name="insBody" Visibility="Collapsed">
              <DockPanel Margin="0,0,0,14">
                <Image x:Name="insIcon" DockPanel.Dock="Left" Width="44" Height="44" Margin="0,0,12,0" Visibility="Collapsed" RenderOptions.BitmapScalingMode="HighQuality"/>
                <StackPanel VerticalAlignment="Center">
                  <TextBlock x:Name="insName" FontSize="18" FontWeight="SemiBold" TextWrapping="Wrap"/>
                  <TextBlock x:Name="insSub" Foreground="@Sub@" TextWrapping="Wrap" Margin="0,1,0,0"/>
                </StackPanel>
              </DockPanel>
              <TextBlock x:Name="insDesc" TextWrapping="Wrap" LineHeight="19" Opacity="0.9" Margin="0,-4,0,14"/>
              <Border BorderBrush="@Border@" BorderThickness="1" CornerRadius="6" Background="@Card@" Margin="0,0,0,12">
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="*"/>
                  </Grid.ColumnDefinitions>
                  <StackPanel Grid.Column="0" Margin="11,9">
                    <TextBlock Text="[[ins_usb_short]]" Foreground="@Sub@" FontSize="12"/>
                    <TextBlock x:Name="insUsb" FontFamily="Consolas" Margin="0,7,0,0" TextWrapping="Wrap"/>
                  </StackPanel>
                  <Border Grid.Column="1" BorderBrush="@Border@" BorderThickness="1,0,0,0">
                    <StackPanel Margin="11,9">
                      <TextBlock Text="[[ins_pc_short]]" Foreground="@Sub@" FontSize="12"/>
                      <TextBlock x:Name="insPc" FontFamily="Consolas" Margin="0,7,0,0" TextWrapping="Wrap"/>
                    </StackPanel>
                  </Border>
                </Grid>
              </Border>
              <TextBlock Text="[[ins_latest]]" Foreground="@Sub@" FontSize="12" Margin="0,0,0,4"/>
              <Border BorderBrush="@Border@" BorderThickness="1" CornerRadius="5" Background="@Card@" Padding="9,6" Margin="0,0,0,11">
                <DockPanel>
                  <Button x:Name="insCheck" DockPanel.Dock="Right" Content="[[ins_check]]" Style="{StaticResource Link}" Margin="6,0,0,0"/>
                  <TextBlock x:Name="insLatest" FontFamily="Consolas" TextWrapping="Wrap" VerticalAlignment="Center"/>
                </DockPanel>
              </Border>
              <TextBlock Text="[[ins_silent]]" Foreground="@Sub@" FontSize="12" Margin="0,0,0,4"/>
              <Border BorderBrush="@Border@" BorderThickness="1" CornerRadius="5" Background="@Card@" Padding="9,6" Margin="0,0,0,11">
                <TextBlock x:Name="insSilent" FontFamily="Consolas" TextWrapping="Wrap"/>
              </Border>
              <StackPanel Visibility="Collapsed">
              <TextBlock Text="[[sha_label]]" Foreground="@Sub@" FontSize="12" Margin="0,0,0,4"/>
              <Border BorderBrush="@Border@" BorderThickness="1" CornerRadius="5" Background="@Card@" Padding="9,6" Margin="0,0,0,11">
                <DockPanel>
                  <Button x:Name="insShaCopy" DockPanel.Dock="Right" Content="[[copy]]" Style="{StaticResource Link}" Margin="6,0,0,0"/>
                  <Button x:Name="insShaBtn" DockPanel.Dock="Right" Content="[[sha_calc]]" Padding="8,2" MinHeight="22" Margin="8,0,0,0" Visibility="Collapsed"/>
                  <TextBlock x:Name="insSha" FontFamily="Consolas" FontSize="12" TextWrapping="Wrap" VerticalAlignment="Center"/>
                </DockPanel>
              </Border>
              <TextBlock x:Name="insShaState" FontSize="12" TextWrapping="Wrap" Margin="0,-6,0,11"/>
              <TextBlock Text="[[ins_source]]" Foreground="@Sub@" FontSize="12" Margin="0,0,0,4"/>
              <Border BorderBrush="@Border@" BorderThickness="1" CornerRadius="5" Background="@Card@" Padding="9,6" Margin="0,0,0,11">
                <TextBlock x:Name="insSource" FontFamily="Consolas" TextWrapping="Wrap"/>
              </Border>
              </StackPanel>
              <TextBlock Text="[[ins_file]]" Foreground="@Sub@" FontSize="12" Margin="0,0,0,4"/>
              <Border BorderBrush="@Border@" BorderThickness="1" CornerRadius="5" Background="@Card@" Padding="9,6" Margin="0,0,0,11">
                <TextBlock x:Name="insFile" FontFamily="Consolas" TextWrapping="Wrap"/>
              </Border>
              <TextBlock x:Name="insDetect" Visibility="Collapsed"/>
              <TextBlock x:Name="insPost" Visibility="Collapsed"/>
              <UniformGrid Columns="2" Margin="0,4,0,0">
                <Button x:Name="insDl" Content="[[ins_dl]]" Margin="0,0,3,6"/>
                <Button x:Name="insInst" Content="[[ins_inst]]" Margin="3,0,0,6" ToolTipService.ShowOnDisabled="True" ToolTip="[[tip_install]]"/>
                <Button x:Name="insOpen" Content="[[ins_open]]" Margin="0,0,3,0"/>
                <Button x:Name="insEdit" Content="[[edit_app]]" Margin="3,0,0,0"/>
              </UniformGrid>
            </StackPanel>
          </StackPanel>
        </ScrollViewer>
      </Border>
      <DataGrid Grid.Column="0" x:Name="grid" AutoGenerateColumns="False" CanUserAddRows="False" CanUserDeleteRows="False"
                IsReadOnly="True" HeadersVisibility="Column" GridLinesVisibility="Horizontal" SelectionMode="Single"
                SelectionUnit="FullRow" BorderThickness="0" RowHeight="40" CanUserResizeRows="False">
        <DataGrid.Columns>
          <DataGridTemplateColumn Width="40" CanUserResize="False">
            <DataGridTemplateColumn.Header>
              <CheckBox x:Name="chkAll" Margin="0" Padding="0" HorizontalAlignment="Center"/>
            </DataGridTemplateColumn.Header>
            <DataGridTemplateColumn.CellTemplate>
              <DataTemplate>
                <CheckBox IsChecked="{Binding Sel, Mode=TwoWay, UpdateSourceTrigger=PropertyChanged}" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0" Padding="0"/>
              </DataTemplate>
            </DataGridTemplateColumn.CellTemplate>
          </DataGridTemplateColumn>
          <DataGridTemplateColumn Header="[[col_app]]" Width="2*" SortMemberPath="Name">
            <DataGridTemplateColumn.CellTemplate>
              <DataTemplate>
                <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                  <Grid Width="28" Height="28" Margin="0,0,11,0">
                    <Border CornerRadius="7" Background="@Scroll@" BorderBrush="@Border@" BorderThickness="1"/>
                    <Border x:Name="lt" CornerRadius="7" Background="{Binding Color}">
                      <TextBlock Text="{Binding Initial}" Foreground="{Binding ColorFg}" FontSize="12" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                    </Border>
                    <Image x:Name="im" Source="{Binding Icon}" Width="18" Height="18" Visibility="Collapsed" RenderOptions.BitmapScalingMode="HighQuality"/>
                  </Grid>
                  <TextBlock Text="{Binding Name}" VerticalAlignment="Center" FontWeight="SemiBold"/>
                </StackPanel>
                <DataTemplate.Triggers>
                  <DataTrigger Binding="{Binding HasIcon}" Value="y">
                    <Setter TargetName="lt" Property="Visibility" Value="Collapsed"/>
                    <Setter TargetName="im" Property="Visibility" Value="Visible"/>
                  </DataTrigger>
                </DataTemplate.Triggers>
              </DataTemplate>
            </DataGridTemplateColumn.CellTemplate>
          </DataGridTemplateColumn>
          <DataGridTemplateColumn Header="[[col_usb]]" Width="*" SortMemberPath="Version">
            <DataGridTemplateColumn.CellTemplate>
              <DataTemplate>
                <TextBlock FontFamily="Consolas" VerticalAlignment="Center">
                  <TextBlock.Style>
                    <Style TargetType="TextBlock">
                      <Setter Property="Text" Value="{Binding Version}"/>
                      <Style.Triggers>
                        <DataTrigger Binding="{Binding Version}" Value="">
                          <Setter Property="Text" Value="&#x2013;"/>
                          <Setter Property="Foreground" Value="@Sub@"/>
                          <Setter Property="Opacity" Value="0.6"/>
                        </DataTrigger>
                      </Style.Triggers>
                    </Style>
                  </TextBlock.Style>
                </TextBlock>
              </DataTemplate>
            </DataGridTemplateColumn.CellTemplate>
          </DataGridTemplateColumn>
          <DataGridTemplateColumn Header="[[col_pc]]" Width="*" SortMemberPath="Installed">
            <DataGridTemplateColumn.CellTemplate>
              <DataTemplate>
                <TextBlock FontFamily="Consolas" VerticalAlignment="Center">
                  <TextBlock.Style>
                    <Style TargetType="TextBlock">
                      <Setter Property="Text" Value="{Binding Installed}"/>
                      <Style.Triggers>
                        <DataTrigger Binding="{Binding Installed}" Value="">
                          <Setter Property="Text" Value="&#x2013;"/>
                          <Setter Property="Foreground" Value="@Sub@"/>
                          <Setter Property="Opacity" Value="0.6"/>
                        </DataTrigger>
                      </Style.Triggers>
                    </Style>
                  </TextBlock.Style>
                </TextBlock>
              </DataTemplate>
            </DataGridTemplateColumn.CellTemplate>
          </DataGridTemplateColumn>
          <DataGridTextColumn Header="[[col_size]]" Binding="{Binding Size}" Width="80" FontFamily="Consolas" SortMemberPath="Bytes"/>
          <DataGridTemplateColumn Header="[[col_status]]" Width="2*" SortMemberPath="Status">
            <DataGridTemplateColumn.CellTemplate>
              <DataTemplate>
                <StackPanel VerticalAlignment="Center">
                  <Border x:Name="b" CornerRadius="5" Padding="7,1,7,2" HorizontalAlignment="Left" Background="@NoneBg@" BorderBrush="@NoneBd@" BorderThickness="1">
                    <TextBlock x:Name="t" Text="{Binding Status}" FontSize="12" Foreground="@NoneFg@" TextTrimming="CharacterEllipsis"/>
                  </Border>
                  <ProgressBar x:Name="pb" IsIndeterminate="True" Height="3" Margin="0,3,10,0" Visibility="Collapsed"/>
                </StackPanel>
                <DataTemplate.Triggers>
                  <DataTrigger Binding="{Binding Busy}" Value="y"><Setter TargetName="pb" Property="Visibility" Value="Visible"/></DataTrigger>
                  <DataTrigger Binding="{Binding Kind}" Value="ok"><Setter TargetName="b" Property="Background" Value="@OkBg@"/><Setter TargetName="b" Property="BorderBrush" Value="@OkBd@"/><Setter TargetName="t" Property="Foreground" Value="@OkFg@"/></DataTrigger>
                  <DataTrigger Binding="{Binding Kind}" Value="new"><Setter TargetName="b" Property="Background" Value="@NewBg@"/><Setter TargetName="b" Property="BorderBrush" Value="@NewBd@"/><Setter TargetName="t" Property="Foreground" Value="@NewFg@"/></DataTrigger>
                  <DataTrigger Binding="{Binding Kind}" Value="err"><Setter TargetName="b" Property="Background" Value="@ErrBg@"/><Setter TargetName="b" Property="BorderBrush" Value="@ErrBd@"/><Setter TargetName="t" Property="Foreground" Value="@ErrFg@"/></DataTrigger>
                  <DataTrigger Binding="{Binding Kind}" Value="pc"><Setter TargetName="b" Property="Background" Value="@PcBg@"/><Setter TargetName="b" Property="BorderBrush" Value="@PcBd@"/><Setter TargetName="t" Property="Foreground" Value="@PcFg@"/></DataTrigger>
                </DataTemplate.Triggers>
              </DataTemplate>
            </DataGridTemplateColumn.CellTemplate>
          </DataGridTemplateColumn>
        </DataGrid.Columns>
      </DataGrid>
      </Grid>
      </Grid>
    </DockPanel>
  </Grid>
  </DockPanel>
</Window>
'@

try {
    Ensure-Dir (Get-RepoDir)
    Ensure-Dir $ExtrasDir
    Set-HelperVisibility
    Load-Apps
    Load-Sets

    $script:Win = New-Win $MainXaml $null
    $script:Win.Title = ('{0} {1} {2}' -f $AppTitle, $AppEdition, $AppVersion)
    foreach ($n in 'txtSearch', 'btnTweaks', 'btnDrivers', 'btnCheck', 'btnUpdate', 'btnAdd', 'btnEdit', 'btnSettings', 'lstCats', 'lstSets', 'grid', 'txtStatus', 'bar', 'btnSelAll', 'btnSaveSet', 'btnStop', 'btnInstall', 'txtRepo', 'txtNet', 'stUsb', 'stUpd', 'stPc', 'stRepo', 'txtBrand', 'txtVer', 'txtSetsEmpty', 'txtDisk', 'barDisk', 'cardUsb', 'cardUpd', 'cardPc', 'dotNet', 'insShaState', 'insEmpty', 'insBody', 'insIcon', 'insName', 'insSub', 'insUsb', 'insPc', 'insLatest', 'insSource', 'insFile', 'insSilent', 'insDetect', 'insPost', 'insEdit', 'insOpen', 'insSha', 'insShaBtn', 'insDl', 'insInst', 'txtSearchPh', 'insCheck', 'insShaCopy', 'btnCopyRepo', 'chkAll', 'filterBar', 'txtFilter', 'btnClearFilter', 'badgeUpd', 'badgeUpdText', 'btnReset', 'btnNewSet', 'rootDock', 'capMin', 'capMax', 'capMaxGlyph', 'capClose', 'capTitle', 'capVer', 'actionBar', 'sysHost', 'sysDrv', 'sysTw', 'sysDrvTitle', 'sysTwTitle', 'insPane', 'insDesc', 'btnLinux', 'btnCleaner', 'btnLang', 'txtLang', 'btnUpdDl', 'btnUpdInst') {
        Set-Variable -Name $n -Scope Script -Value $script:Win.FindName($n)
    }
    $script:txtBrand.Text = $AppTitle
    $script:capTitle.Text = ($AppTitle + ' ' + $AppEdition)
    $script:capVer.Text = [string]$AppVersion
    $script:capMin.add_Click({ $script:Win.WindowState = 'Minimized' })
    $script:capMax.add_Click({
        if ([string]$script:Win.WindowState -eq 'Maximized') { $script:Win.WindowState = 'Normal' } else { $script:Win.WindowState = 'Maximized' }
    })
    $script:capClose.add_Click({ $script:Win.Close() })
    $script:Win.add_StateChanged({
        try {
            if ([string]$script:Win.WindowState -eq 'Maximized') {
                $script:rootDock.Margin = New-Object System.Windows.Thickness(7)
                $script:capMaxGlyph.Text = [string][char]0xE923
            } else {
                $script:rootDock.Margin = New-Object System.Windows.Thickness(0)
                $script:capMaxGlyph.Text = [string][char]0xE922
            }
        } catch { }
    })
    $script:txtVer.Text = ($AppEdition + '  -  ' + ((T 'version_n') -f $AppVersion))
    $script:grid.ItemsSource = $script:Table.DefaultView
    $script:txtStatus.Text = (T 'loading')
    Write-Log ("App started, version $AppVersion, from $Root")
    Write-EarlyLog 'Main window created, about to show it'

    $script:Table.add_ColumnChanged({ param($s, $e) if ($e.Column.ColumnName -eq 'Sel') { Update-SelText } })
    # a ticked box must be saved at once; otherwise switching category or filter throws the tick away
    $script:grid.AddHandler([System.Windows.Controls.Primitives.ToggleButton]::ClickEvent, [System.Windows.RoutedEventHandler]{ param($src, $e)
        try {
            $rv = $e.OriginalSource.DataContext
            if ($rv -is [System.Data.DataRowView]) { $rv.EndEdit() }
            [void]$script:grid.CommitEdit('Row', $true)
        } catch { }
    })
    $script:txtSearch.add_TextChanged({
        if ($script:txtSearch.Text) { $script:txtSearchPh.Visibility = 'Collapsed' } else { $script:txtSearchPh.Visibility = 'Visible' }
        Update-Filter
    })
    $script:lstCats.add_SelectionChanged({ Hide-SysView; Update-Filter })
    $script:lstCats.add_PreviewMouseLeftButtonUp({ Hide-SysView })
    $script:Win.add_PreviewMouseLeftButtonDown({ param($src, $e)
        if (-not $script:QuickFilter) { return }
        try {
            $keep = @($script:grid, $script:insPane, $script:actionBar, $script:filterBar, $script:cardUsb, $script:cardUpd, $script:cardPc, $script:sysHost)
            $o = $e.OriginalSource
            $n = 0
            while ($o -and $n -lt 80) {
                $n++
                foreach ($k in $keep) { if ([object]::ReferenceEquals($o, $k)) { return } }
                if ($o -is [System.Windows.Controls.Primitives.ButtonBase] -or $o -is [System.Windows.Controls.Primitives.TextBoxBase] -or $o -is [System.Windows.Controls.Primitives.ScrollBar]) { return }
                $par = $null
                if ($o -is [System.Windows.Media.Visual]) { $par = [System.Windows.Media.VisualTreeHelper]::GetParent($o) }
                if (-not $par -and ($o -is [System.Windows.FrameworkElement] -or $o -is [System.Windows.FrameworkContentElement])) { $par = $o.Parent }
                $o = $par
            }
            Set-QuickFilter $script:QuickFilter
        } catch { }
    })
    $script:Win.add_PreviewKeyDown({ param($src, $e)
        if ([string]$e.Key -eq 'Escape' -and $script:QuickFilter) { Set-QuickFilter $script:QuickFilter; $e.Handled = $true }
    })
    $script:lstSets.add_SelectionChanged({
        $ix = $script:lstSets.SelectedIndex
        if ($ix -lt 0 -or $ix -ge $script:Sets.Count) { return }
        $ids = @($script:Sets[$ix].ids)
        foreach ($r in $script:Table.Rows) { $r['Sel'] = ($ids -contains [string]$r['Id']) }
        $script:lstSets.SelectedIndex = -1
        Update-SelText
    })
    $script:btnSelAll.add_Click({
        $view = $script:Table.DefaultView
        $all = $true
        foreach ($rv in $view) { if ($rv['Sel'] -ne $true) { $all = $false } }
        foreach ($rv in $view) { $rv.Row['Sel'] = (-not $all) }
        Update-SelText
    })
    $script:btnSaveSet.add_Click({
        $ids = @(Get-SelectedIds)
        if ($ids.Count -eq 0) { Msg (T 'msg_none_selected'); return }
        $n = Show-Input (T 'msg_set_name') '' $script:Win
        if (-not $n) { return }
        $existing = $null
        foreach ($s in $script:Sets) { if ($s.name -eq $n) { $existing = $s } }
        if ($existing) { $existing.ids = $ids } else { [void]$script:Sets.Add(@{ name = $n; ids = $ids }) }
        Save-Sets
        Rebuild-Lists
    })
    $script:btnInstall.add_Click({ if (-not $script:JobRunning) { Start-InstallJob } })
    $script:btnUpdDl.add_Click({
        if ($script:JobRunning) { return }
        $l = Get-UpdateLists
        if ($l.dl.Count -eq 0) { Msg (T 'upd_nothing'); return }
        Write-Log ('Download all updates pressed: ' + $l.dl.Count + ' apps')
        Start-DownloadJob $l.dl
    })
    $script:btnUpdInst.add_Click({
        if ($script:JobRunning) { return }
        $l = Get-UpdateLists
        if ($l.inst.Count -eq 0) { Msg (T 'upd_nothing'); return }
        $ids = @($l.inst | ForEach-Object { [string]$_.id })
        foreach ($r in $script:Table.Rows) { $r['Sel'] = ($ids -contains [string]$r['Id']) }
        Write-Log ('Install all updates pressed: ' + $ids.Count + ' apps')
        Start-InstallJob
    })
    $script:btnNewSet.add_Click({ $script:btnSaveSet.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))) })
    $script:btnReset.add_Click({
        $script:txtSearch.Text = ''
        if ($script:QuickFilter) { Set-QuickFilter $script:QuickFilter }
        $script:lstCats.SelectedIndex = 0
        Update-Filter
    })
    $script:btnStop.add_Click({
        if ($script:JobRunning) {
            $script:StopRequested = $true
            $script:btnStop.IsEnabled = $false
            $script:txtStatus.Text = (T 'job_stopping')
            Write-Log 'Stop pressed'
        }
    })
    $script:btnCheck.add_Click({ Start-UpdateJob $true $null $false })
    $script:btnUpdate.add_Click({
        $ids = @(Get-SelectedIds)
        if ($ids.Count -gt 0) {
            Write-Log ('Check and update pressed with {0} ticked: {1}' -f $ids.Count, ($ids -join ', '))
            Start-CheckThenOffer $ids $false
        } else {
            Write-Log 'Check and update pressed with nothing ticked: checking all apps'
            Start-CheckThenOffer $null $false
        }
    })
    $script:btnAdd.add_Click({
        $r = Show-AddDialog $script:Win
        if ($r.changed) { Refresh-All; Start-IconFetch }
        if ($r.download) { Start-UpdateJob $false @($r.download) $false }
    })
    $script:btnEdit.add_Click({ Edit-Selected })
    $script:insEdit.add_Click({ Edit-Selected })
    $script:insCheck.add_Click({
        $rv = $script:grid.SelectedItem
        if ($rv -and -not $script:JobRunning) { Start-UpdateJob $true @([string]$rv['Id']) $false }
    })
    $script:insShaCopy.add_Click({ try { [System.Windows.Clipboard]::SetText([string]$script:insSha.Text) } catch { } })
    $script:btnCopyRepo.add_Click({ try { [System.Windows.Clipboard]::SetText((Get-RepoDir)) } catch { } })
    $script:btnClearFilter.add_Click({ if ($script:QuickFilter) { Set-QuickFilter $script:QuickFilter } })
    $script:chkAll.add_Click({
        $on = [bool]$script:chkAll.IsChecked
        foreach ($rv in $script:Table.DefaultView) { $rv.Row['Sel'] = $on }
        Update-SelText
    })
    $script:insDl.add_Click({
        $rv = $script:grid.SelectedItem
        if ($rv -and -not $script:JobRunning) { Start-UpdateJob $false @([string]$rv['Id']) $false }
    })
    $script:insInst.add_Click({
        $rv = $script:grid.SelectedItem
        if ($rv -and -not $script:JobRunning) { Start-InstallJob @([string]$rv['Id']) }
    })
    $script:insShaBtn.add_Click({
        $rv = $script:grid.SelectedItem
        if (-not $rv) { return }
        $a = $script:AppById[[string]$rv['Id']]
        if (-not $a) { return }
        $script:Win.Cursor = [System.Windows.Input.Cursors]::Wait
        try { [void](Get-AppSha $a $true); Save-Apps } catch { Write-Log ('Hash failed: ' + $_.Exception.Message) } finally { $script:Win.Cursor = $null }
        Update-Inspector
    })
    $script:insOpen.add_Click({
        $rv = $script:grid.SelectedItem
        if (-not $rv) { return }
        $dir = Join-Path (Get-RepoDir) ([string]$rv['Id'])
        if (-not (Test-Path -LiteralPath $dir)) { $dir = Get-RepoDir }
        try { [void](Start-Proc 'explorer.exe' ('"' + $dir + '"') $false $null) } catch { }
    })
    $script:grid.add_SelectionChanged({ Update-Inspector })
    $script:cardUsb.add_MouseLeftButtonUp({ Set-QuickFilter 'usb' })
    $script:cardUpd.add_MouseLeftButtonUp({ Set-QuickFilter 'upd' })
    $script:cardPc.add_MouseLeftButtonUp({ Set-QuickFilter 'pc' })
    $script:btnDrivers.add_Click({ Toggle-SysView })
    $script:btnTweaks.add_Click({ Toggle-SysView })
    $script:btnCleaner.add_Click({
        if (-not (Get-Command Show-Cleaner -ErrorAction SilentlyContinue)) { Msg (T 'cleaner_missing') 'Warning'; return }
        try { Show-Cleaner $script:Win } catch { Write-Log ('Cleaner failed: ' + $_.Exception.Message); Msg $_.Exception.Message 'Warning' }
    })
    $script:btnLinux.add_Click({
        try {
            $lx = Join-Path (Join-Path $Root 'Linux') 'Get-LinuxInstallers.ps1'
            if (-not (Test-Path -LiteralPath $lx)) { Msg (T 'linux_missing') 'Warning'; return }
            Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -NoExit -File "' + $lx + '"')
            Write-Log 'Linux installer download started'
        } catch { Msg $_.Exception.Message 'Warning' }
    })
    $cl = [string]$script:S.lang; if (-not $cl) { $cl = 'en' }
    $script:txtLang.Text = $cl.ToUpper()
    $script:btnLang.add_Click({ try { Switch-Language } catch { Write-Log ('Language switch failed: ' + $_.Exception.Message); Msg $_.Exception.Message 'Warning' } })
    $script:btnSettings.add_Click({
        $script:PendingUsb = ''
        if (Show-Settings $script:Win) { Refresh-All }
        if ($script:PendingUsb) { $d = $script:PendingUsb; $script:PendingUsb = ''; Start-UsbJob $d }
    })
    $script:Win.add_Closing({ param($s, $e)
        if ($script:JobRunning -and -not (Ask (T 'msg_confirm_close'))) { $e.Cancel = $true }
    })

    $script:Timer = New-Object System.Windows.Threading.DispatcherTimer
    $script:Timer.Interval = [TimeSpan]::FromMilliseconds(300)
    $script:Timer.add_Tick({
        try { Invoke-JobTick } catch { Write-Log ('Tick error: ' + $_.Exception.Message) }
        try { Complete-IconFetch } catch { Write-Log ('Icon tick error: ' + $_.Exception.Message) }
        try { Complete-AppUpdateCheck } catch { Write-Log ('App update tick error: ' + $_.Exception.Message) }
    })
    $script:Timer.Start()

    $script:Win.add_ContentRendered({
        if ($script:Started) { return }
        $script:Started = $true
        try { $script:Win.Topmost = $true; [void]$script:Win.Activate(); $script:Win.Topmost = $false } catch { }
        $script:Win.Cursor = [System.Windows.Input.Cursors]::Wait
        Write-EarlyLog 'Window is on screen, loading the app list'
        try { Refresh-All; Write-EarlyLog 'Loading finished' }
        catch {
            Write-Log ('Loading failed: ' + $_.Exception.Message)
            Msg ($_.Exception.Message + "`r`n" + $_.ScriptStackTrace) 'Error'
        }
        finally { $script:Win.Cursor = $null }
        try { Show-UpdateResult } catch { }
        if ($script:S.autoCheck) { Start-CheckThenOffer $null $true } else { Start-IconFetch }
        if ($script:S.appUpdate) { try { Start-AppUpdateCheck $true } catch { } }
    })

    [void]$script:Win.ShowDialog()
    $script:Timer.Stop()
    Write-Log 'App closed'
} catch {
    $msg = $_.Exception.Message + "`r`n" + $_.ScriptStackTrace
    try { Write-Text (Join-Path $DataDir 'error.txt') $msg } catch { }
    [void][System.Windows.MessageBox]::Show($msg, $AppTitle, 'OK', 'Error')
}
