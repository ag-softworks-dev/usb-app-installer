@echo off
title USB App Installer for Linux - get installers
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Get-LinuxInstallers.ps1"
echo.
pause
