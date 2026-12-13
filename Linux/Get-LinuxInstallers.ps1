#requires -version 5.1
# Downloads Linux installer files into the "packages" folder next to this script,
# so "USB App Installer for Linux.sh" can install them on a Linux PC without internet.
# Run on a Windows PC with internet, through "Get Linux installers.cmd". Keep this file plain ASCII.
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkg  = Join-Path $here 'packages'
if (-not (Test-Path -LiteralPath $pkg)) { [void](New-Item -ItemType Directory -Path $pkg -Force) }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# url  = a fixed address that always gives the newest file
# repo = a GitHub project; the newest release file whose name matches "match" is taken
$files = @(
    @{ name = 'Google Chrome';      file = 'google-chrome.deb';    url = 'https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb' },
    @{ name = 'Firefox';            file = 'firefox.tar.xz';       url = 'https://download.mozilla.org/?product=firefox-latest-ssl&os=linux64&lang=en-US' },
    @{ name = 'Brave';              file = 'brave.deb';            repo = 'brave/brave-browser'; match = '^brave-browser_[0-9.]+_amd64\.deb$' },
    @{ name = 'Thunderbird';        file = 'thunderbird.tar.xz';   url = 'https://download.mozilla.org/?product=thunderbird-latest-SSL&os=linux64&lang=en-US' },
    @{ name = 'Discord';            file = 'discord.deb';          url = 'https://discord.com/api/download?platform=linux&format=deb' },
    @{ name = 'Telegram Desktop';   file = 'telegram.tar.xz';      url = 'https://telegram.org/dl/desktop/linux' },
    @{ name = 'Zoom';               file = 'zoom.deb';             url = 'https://zoom.us/client/latest/zoom_amd64.deb' },
    @{ name = 'LibreOffice';        file = 'libreoffice.AppImage'; url = 'https://appimages.libreitalia.org/LibreOffice-fresh.standard-x86_64.AppImage' },
    @{ name = 'Obsidian';           file = 'obsidian.deb';         repo = 'obsidianmd/obsidian-releases'; match = '^obsidian_[0-9.]+_amd64\.deb$' },
    @{ name = 'Joplin';             file = 'joplin.AppImage';      repo = 'laurent22/joplin'; match = '^Joplin-[0-9.]+\.AppImage$' },
    @{ name = 'Visual Studio Code'; file = 'vscode.deb';           url = 'https://update.code.visualstudio.com/latest/linux-deb-x64/stable' },
    @{ name = 'Steam';              file = 'steam.deb';            url = 'https://cdn.akamai.steamstatic.com/client/installer/steam.deb' },
    @{ name = 'Heroic Games Launcher'; file = 'heroic.deb';        repo = 'Heroic-Games-Launcher/HeroicGamesLauncher'; match = 'amd64\.deb$' },
    @{ name = 'Lutris';             file = 'lutris.deb';           repo = 'lutris/lutris'; match = '^lutris_.*_all\.deb$' },
    @{ name = 'Minecraft Launcher'; file = 'minecraft.deb';        url = 'https://launcher.mojang.com/download/Minecraft.deb' },
    @{ name = 'TeamViewer';         file = 'teamviewer.deb';       url = 'https://download.teamviewer.com/download/linux/teamviewer_amd64.deb' },
    @{ name = 'RustDesk';           file = 'rustdesk.deb';         repo = 'rustdesk/rustdesk'; match = '^rustdesk-[0-9.]+-x86_64\.deb$' },
    @{ name = 'Bitwarden';          file = 'bitwarden.deb';        url = 'https://vault.bitwarden.com/download/?app=desktop&platform=linux&variant=deb' },
    @{ name = 'KeePassXC';          file = 'keepassxc.AppImage';   repo = 'keepassxreboot/keepassxc'; match = '^KeePassXC-[0-9.]+-x86_64\.AppImage$' },
    @{ name = 'balenaEtcher';       file = 'etcher.deb';           repo = 'balena-io/etcher'; match = '^balena-etcher_[0-9.]+_amd64\.deb$' },
    @{ name = 'Angry IP Scanner';   file = 'ipscan.deb';           repo = 'angryip/ipscan'; match = '^ipscan_[0-9.]+_amd64\.deb$' },
    @{ name = 'LocalSend';          file = 'localsend.deb';        repo = 'localsend/localsend'; match = 'linux-x86-64\.deb$' }
)

function Get-ReleaseUrl([string]$repo, [string]$match) {
    $wc = New-Object Net.WebClient
    $wc.Headers.Add('User-Agent', 'USB-App-Installer')
    $json = $wc.DownloadString('https://api.github.com/repos/' + $repo + '/releases/latest')
    $rel = $json | ConvertFrom-Json
    foreach ($a in $rel.assets) { if ([string]$a.name -match $match) { return [string]$a.browser_download_url } }
    throw ('no file matching "' + $match + '" in the newest release')
}

Write-Host 'USB App Installer for Linux - downloading installer files to the stick'
Write-Host ('Folder: ' + $pkg)
Write-Host ''
$ok = 0; $bad = 0
foreach ($f in $files) {
    $dest = Join-Path $pkg $f.file
    $tmp  = $dest + '.part'
    Write-Host ('{0,-24} ' -f $f.name) -NoNewline
    try {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force }
        $wc = New-Object Net.WebClient
        $wc.Headers.Add('User-Agent', 'Mozilla/5.0 (X11; Linux x86_64)')
        $src = [string]$f.url
        if ($f.repo) { $src = Get-ReleaseUrl $f.repo $f.match }
        $wc.DownloadFile($src, $tmp)
        $len = (Get-Item -LiteralPath $tmp).Length
        if ($len -lt 100000) { throw 'the server sent something too small to be the installer' }
        Move-Item -LiteralPath $tmp -Destination $dest -Force
        Write-Host ('OK   {0:N0} MB' -f ($len / 1MB))
        $ok++
    } catch {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        Write-Host ('FAILED: ' + $_.Exception.Message)
        $bad++
    }
}
Write-Host ''
Write-Host ("Finished. Downloaded: $ok, failed: $bad.")
Write-Host 'On a Linux PC these apps now show "(on stick)" and install without internet.'
