@echo off
rem USB App Installer - double-click this file to start.
if not exist "%~dp0Data" mkdir "%~dp0Data"
>>"%~dp0Data\start-log.txt" echo %date% %time%  Start.cmd double-clicked
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0App\Run.ps1"
