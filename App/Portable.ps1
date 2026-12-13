#requires -version 5.1
# Installs an app that has no installer of its own: a portable .exe, a .zip with program files,
# or a .zip that only wraps a setup program. Called by Installer.ps1. Keep this file plain ASCII.
param(
    [string]$Src,
    [string]$Name,
    [string]$Id,
    [string]$Version = '',
    [string]$SilentArgs = ''
)
$ErrorActionPreference = 'Stop'
$work = $null
$code = 0
$ranSetup = $false
try {
    if ($SilentArgs.StartsWith('x:')) { $SilentArgs = $SilentArgs.Substring(2) }
    if (-not (Test-Path -LiteralPath $Src)) { throw "File not found: $Src" }
    $ext = [IO.Path]::GetExtension($Src).ToLower()
    $safe = ($Name -replace '[\\/:*?"<>|]', '').Trim()
    if (-not $safe) { $safe = $Id }
    $dest = Join-Path $env:ProgramFiles $safe
    $isPortable = ([IO.Path]::GetFileName($Src) -match '_portable_') -or ($ext -eq '.exe')

    if ($ext -eq '.zip') {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $work = Join-Path $env:TEMP ('uai-' + [guid]::NewGuid().ToString('N'))
        [System.IO.Compression.ZipFile]::ExtractToDirectory($Src, $work)
        if (-not $isPortable) {
            # a zip that only wraps a setup program: run that program
            $setup = Get-ChildItem -LiteralPath $work -Recurse -File | Where-Object { $_.Extension -in @('.exe', '.msi') } | Sort-Object Length -Descending | Select-Object -First 1
            if ($setup) {
                if ($setup.Extension -eq '.msi') {
                    $p = Start-Process -FilePath 'msiexec.exe' -ArgumentList ('/i "{0}" /qn /norestart MSIRESTARTMANAGERCONTROL=Disable' -f $setup.FullName) -Wait -PassThru
                } elseif ($SilentArgs) {
                    $p = Start-Process -FilePath $setup.FullName -ArgumentList $SilentArgs -WorkingDirectory $setup.DirectoryName -Wait -PassThru
                } else {
                    $p = Start-Process -FilePath $setup.FullName -WorkingDirectory $setup.DirectoryName -Wait -PassThru
                }
                $code = [int]$p.ExitCode
                $ranSetup = $true
            }
            $isPortable = $true
        }
        if (-not $ranSetup) {
            if (-not (Test-Path -LiteralPath $dest)) { [void](New-Item -ItemType Directory -Path $dest -Force) }
            Copy-Item -Path (Join-Path $work '*') -Destination $dest -Recurse -Force
        }
    } else {
        if (-not (Test-Path -LiteralPath $dest)) { [void](New-Item -ItemType Directory -Path $dest -Force) }
        Copy-Item -LiteralPath $Src -Destination (Join-Path $dest ($safe + '.exe')) -Force
    }

    if (-not $ranSetup) {
    # choose the program to start
    $want = ($Name -replace '[^a-zA-Z0-9]', '').ToLower()
    $is64 = [Environment]::Is64BitOperatingSystem
    $best = $null; $bestScore = -9999
    foreach ($e in @(Get-ChildItem -LiteralPath $dest -Recurse -File -Filter '*.exe')) {
        $b = $e.BaseName.ToLower()
        $s = 0
        if ($b -eq $want) { $s += 100 }
        elseif ($b -eq ($want + '64')) { $s += 100 }
        elseif ($b.StartsWith($want)) { $s += 20 }
        if ($b -match '(64a|arm64|arm)$') { $s -= 60 }
        elseif ($b -match '64$') { if ($is64) { $s += 10 } else { $s -= 60 } }
        if ($b -match 'unins|setup|update|crash|helper') { $s -= 50 }
        if ($s -gt $bestScore -or ($s -eq $bestScore -and $best -and $e.Length -gt $best.Length)) { $best = $e; $bestScore = $s }
    }
    if (-not $best) { throw 'No program file found in the package.' }

    # Start menu shortcut
    $lnk = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) ($safe + '.lnk')
    $sh = New-Object -ComObject WScript.Shell
    $sc = $sh.CreateShortcut($lnk)
    $sc.TargetPath = $best.FullName
    $sc.WorkingDirectory = $best.DirectoryName
    $sc.Save()

    # entry in "Installed apps", so Windows and this app can see it and remove it
    $key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\UAI_' + ($Id -replace '[^a-zA-Z0-9_-]', '_')
    $regPath = $key -replace '^HKLM:\\', 'HKLM\'
    if (-not (Test-Path -LiteralPath $key)) { [void](New-Item -Path $key -Force) }
    $un = 'cmd.exe /c rmdir /s /q "{0}" & del /q "{1}" & reg delete "{2}" /f' -f $dest, $lnk, $regPath
    Set-ItemProperty -LiteralPath $key -Name 'DisplayName' -Value $Name
    Set-ItemProperty -LiteralPath $key -Name 'DisplayVersion' -Value $Version
    Set-ItemProperty -LiteralPath $key -Name 'Publisher' -Value 'Portable app (USB App Installer)'
    Set-ItemProperty -LiteralPath $key -Name 'InstallLocation' -Value $dest
    Set-ItemProperty -LiteralPath $key -Name 'DisplayIcon' -Value $best.FullName
    Set-ItemProperty -LiteralPath $key -Name 'UninstallString' -Value $un
    Set-ItemProperty -LiteralPath $key -Name 'NoModify' -Value 1 -Type DWord
    Set-ItemProperty -LiteralPath $key -Name 'NoRepair' -Value 1 -Type DWord
    $code = 0
    }
}
catch {
    try { [Console]::Error.WriteLine($_.Exception.Message) } catch { }
    $code = 1
}
finally {
    if ($work) { try { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue } catch { } }
}
exit $code
