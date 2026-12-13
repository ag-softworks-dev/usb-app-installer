#requires -version 5.1
# Builds "USB App Installer Setup.exe": one program that carries the whole app inside it.
# Run it through Make-Setup.cmd. Keep this file plain ASCII.

$ErrorActionPreference = 'Stop'
$AppDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$Root    = Split-Path -Parent $AppDir
$OutExe  = Join-Path $Root 'USB App Installer Setup.exe'
$ExeName = 'USB App Installer for Windows.exe'

function Invoke-Csc([string[]]$arguments) {
    & $script:Csc @arguments
    if ($LASTEXITCODE -ne 0) { throw "The C# compiler reported an error (code $LASTEXITCODE). See the messages above." }
}

$script:Csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $script:Csc)) { $script:Csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path -LiteralPath $script:Csc)) { throw 'The C# compiler that ships with Windows was not found on this PC.' }

$work  = Join-Path $env:TEMP ('uai-setup-' + [guid]::NewGuid().ToString('N'))
$stage = Join-Path $work 'stage'
$zip   = Join-Path $work 'payload.zip'
[void](New-Item -ItemType Directory -Path $stage -Force)

try {
    Write-Host 'Collecting the app files...'
    Copy-Item -LiteralPath $AppDir -Destination (Join-Path $stage 'App') -Recurse -Force
    # build tools and old backups are not needed on the USB drive
    foreach ($pat in 'Installer-*-backup.ps1', 'Setup.cs', 'BuildSetup.ps1', 'UsbSetup.ps1', 'Launcher.cs') {
        Get-ChildItem -LiteralPath (Join-Path $stage 'App') -Filter $pat -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    }

    $dataOut = Join-Path $stage 'Data'
    [void](New-Item -ItemType Directory -Path $dataOut -Force)
    foreach ($f in 'apps.json', 'sets.json', 'settings.json') {
        $src = Join-Path (Join-Path $Root 'Data') $f
        if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $dataOut $f) -Force }
    }

    $linux = Join-Path $Root 'Linux'
    if (Test-Path -LiteralPath $linux) { Copy-Item -LiteralPath $linux -Destination (Join-Path $stage 'Linux') -Recurse -Force }

    $extras = Join-Path $Root 'Extras'
    if (Test-Path -LiteralPath $extras) { Copy-Item -LiteralPath $extras -Destination (Join-Path $stage 'Extras') -Recurse -Force }

    foreach ($f in 'autorun.inf', 'Start.cmd', 'README.txt', 'USB App Installer for Linux.sh') {
        $src = Join-Path $Root $f
        if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $stage $f) -Force }
    }

    $icon = Join-Path $AppDir 'icon.ico'
    $iconArg = @()
    if (Test-Path -LiteralPath $icon) { $iconArg = @("/win32icon:$icon") }

    Write-Host 'Building the app starter...'
    $launcherArgs = @('/nologo', '/target:winexe', '/optimize+', '/r:System.Windows.Forms.dll') + $iconArg + @("/out:$(Join-Path $stage $ExeName)", (Join-Path $AppDir 'Launcher.cs'))
    Invoke-Csc $launcherArgs

    Write-Host 'Packing...'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($stage, $zip)

    Write-Host 'Building the setup program...'
    if (Test-Path -LiteralPath $OutExe) { Remove-Item -LiteralPath $OutExe -Force }
    $setupArgs = @('/nologo', '/target:winexe', '/optimize+',
        '/r:System.Windows.Forms.dll', '/r:System.Drawing.dll', '/r:System.IO.Compression.dll', '/r:System.IO.Compression.FileSystem.dll') +
        $iconArg + @("/resource:$zip,payload.zip", "/out:$OutExe", (Join-Path $AppDir 'Setup.cs'))
    Invoke-Csc $setupArgs

    $size = [math]::Round((Get-Item -LiteralPath $OutExe).Length / 1MB, 1)
    Write-Host ''
    Write-Host "Done: $OutExe ($size MB)"
}
finally {
    try { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue } catch { }
}
