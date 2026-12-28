@echo off
rem SPDX-FileCopyrightText: 2026 is2baad
rem SPDX-License-Identifier: GPL-3.0-or-later
rem Starts VCL Studio with its link to the game, then opens it in the browser. Close this window to stop it.
rem Drop the game's exchange file (<game folder>\scripts\.data\vcl.json) on this file once to say where the game is.
title VCL Studio
cd /d "%~dp0" 2>nul
if not exist "index.html" goto alone
if not exist "serve.py" goto alone
if not exist "..\tools\studio_bridge.py" goto alone
rem "call": some computers have Python as a .bat file, which would end this one without a word
set "RUN="
call python -c "import sys; sys.exit(sys.version_info < (3, 8))" >nul 2>nul && set "RUN=python"
if not defined RUN call py -3 -c "import sys; sys.exit(sys.version_info < (3, 8))" >nul 2>nul && set "RUN=py -3"
if not defined RUN goto nopython
if "%~1"=="" (call %RUN% serve.py --open) else (%RUN% serve.py --open --remember --storage "%~1")
if errorlevel 1 pause
exit /b

:nopython
echo.
echo The link with the game needs Python 3.8 or later (python.org), and it was not found on this computer.
echo The Studio itself works without it: it opens now. Use "Export" to save a plan as a file.
start "" "%~dp0index.html"
pause
exit /b

:alone
echo Some files are missing next to this one. Extract the whole archive first (right click, Extract All) in a folder
echo of this computer, not of the network, then start this file again from there.
pause
exit /b 1
