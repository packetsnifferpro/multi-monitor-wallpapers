@echo off
rem Double-click to set the wallpapers. Runs set-wallpapers.ps1 from this same folder.
rem -ExecutionPolicy Bypass applies to this one run only; no system setting is changed.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0set-wallpapers.ps1"
echo.
pause
