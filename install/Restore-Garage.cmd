@echo off
rem SPDX-FileCopyrightText: 2026 is2baad
rem SPDX-License-Identifier: GPL-3.0-or-later
rem Vice Coast Living: puts back the looks of cars that are missing, from the copies in the game folder. It only adds. Drop the game folder on this file, or start it and type the folder.
setlocal
if not exist "%~dp0Garage-VCL.ps1" goto alone
if not exist "%~dp0VCL-Common.ps1" goto alone
if "%~1"=="" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Garage-VCL.ps1" -Restore
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Garage-VCL.ps1" -Restore -Target "%~1"
)
set "CODE=%ERRORLEVEL%"
pause
exit /b %CODE%

:alone
echo Some files are missing next to this one. Extract the whole archive first (right click, Extract All), then start again.
pause
exit /b 1
