@echo off
rem SPDX-FileCopyrightText: 2026 is2baad
rem SPDX-License-Identifier: GPL-3.0-or-later
rem Vice Coast Living: removes the mod. It says what that means for your homes, copies the folder of your story saves if you give it, and asks first. Drop the game folder on this file, or start it and type the folder.
setlocal
if not exist "%~dp0Install-VCL.ps1" goto alone
if not exist "%~dp0VCL-Common.ps1" goto alone
if "%~1"=="" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-VCL.ps1" -Uninstall
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-VCL.ps1" -Uninstall -Target "%~1"
)
set "CODE=%ERRORLEVEL%"
pause
exit /b %CODE%

:alone
echo Some files are missing next to this one. Extract the whole archive first (right click, Extract All), then start again.
pause
exit /b 1
