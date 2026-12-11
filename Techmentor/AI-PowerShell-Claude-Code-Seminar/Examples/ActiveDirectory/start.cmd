@echo off
setlocal
title AD Realtime Reporting
rem ---------------------------------------------------------------------------
rem  AD Realtime Reporting launcher
rem  1. Installs/verifies prerequisites (RSAT AD module, Node.js, Electron)
rem  2. Starts the desktop app (it runs in the system tray; this window closes)
rem  Options:  start.cmd --hidden   start minimised to the tray
rem            start.cmd --repair   force reinstall of the app dependencies
rem ---------------------------------------------------------------------------
set "ROOT=%~dp0"
set "APP=%ROOT%App"
set "FORCE="
if /i "%~1"=="--repair" set "FORCE=-Force"

echo.
echo  AD Realtime Reporting
echo  ---------------------
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%APP%\scripts\Install-Prerequisites.ps1" %FORCE%
if errorlevel 1 (
  echo.
  echo  Prerequisite installation failed. Details: "%ROOT%Logs\prereqs.log"
  echo.
  pause
  exit /b 1
)

if not exist "%APP%\node_modules\electron\dist\electron.exe" (
  echo  Electron is missing. Run: start.cmd --repair
  pause
  exit /b 1
)

echo  Launching...
if /i "%~1"=="--hidden" (
  start "" "%APP%\node_modules\electron\dist\electron.exe" "%APP%" --hidden
) else (
  start "" "%APP%\node_modules\electron\dist\electron.exe" "%APP%"
)
exit /b 0
