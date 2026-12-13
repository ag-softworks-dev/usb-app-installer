#requires -version 5.1
# Starter for USB App Installer. It records every start in Data\start-log.txt and
# catches errors that would otherwise close the app without a word. Keep this file plain ASCII.
param([switch]$DebugMode)

$ErrorActionPreference = 'Stop'
$AppDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$Root    = Split-Path -Parent $AppDir
$DataDir = Join-Path $Root 'Data'
$LogFile = Join-Path $DataDir 'start-log.txt'

function Write-StartLog([string]$text) {
    try {
        if (-not (Test-Path -LiteralPath $DataDir)) { [void][IO.Directory]::CreateDirectory($DataDir) }
        $line = '{0}  [pid {1}] {2}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss.fff'), $PID, $text
        [IO.File]::AppendAllText($LogFile, $line + "`r`n")
    } catch { }
    if ($DebugMode) { Write-Host $text }
}

$isAdmin = $false
try {
    $pr = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    $isAdmin = $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
} catch { }

Write-StartLog ('Starter running. Administrator: {0}. PowerShell {1}. Windows {2}. Folder: {3}' -f $isAdmin, $PSVersionTable.PSVersion, [Environment]::OSVersion.Version, $Root)
$global:UaiDebug = [bool]$DebugMode
$main = Join-Path $AppDir 'Installer.ps1'

try {
    if (-not (Test-Path -LiteralPath $main)) { throw 'App\Installer.ps1 is missing.' }
    Write-StartLog 'Loading the app (Installer.ps1)'
    & $main
    Write-StartLog 'The app ended normally'
} catch {
    $m = $_.Exception.Message
    $where = ''
    try { $where = $_.InvocationInfo.PositionMessage } catch { }
    $stack = ''
    try { $stack = $_.ScriptStackTrace } catch { }
    $full = $m + "`r`n" + $where + "`r`n" + $stack
    Write-StartLog ('ERROR: ' + ($full -replace '\s*[\r\n]+\s*', ' | '))
    try { [IO.File]::WriteAllText((Join-Path $DataDir 'error.txt'), $full) } catch { }
    try {
        Add-Type -AssemblyName PresentationFramework
        [void][System.Windows.MessageBox]::Show(("USB App Installer could not start.`r`n`r`n" + $full), 'USB App Installer', 'OK', 'Error')
    } catch { }
    if ($DebugMode) { [void](Read-Host 'Press Enter to close') }
    exit 1
}
if ($DebugMode) { [void](Read-Host 'Finished. Press Enter to close') }
