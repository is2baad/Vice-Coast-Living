# Building VCL Desktop

On Windows 10 or 11, x64:

1. Get the [.NET SDK 10](https://dotnet.microsoft.com/download) (made with 10.0.405) and [Inno Setup 7](https://jrsoftware.org/isinfo.php) (made with 7.1.1). They may be installed, or unpacked in `.tools\dotnet` and `.tools\inno`: then nothing is written outside of this folder.
2. Fill `payload` with the mod, from the top of the repository: `python tools/build_package.py`, then `python desktop/make_payload.py`.
3. In PowerShell, in the folder `desktop`: `.\build.ps1`. The first time, it restores the packages of `payload\licences\VCL-DESKTOP-DEPENDENCIES.md` from nuget.org.
4. `dist` holds `VCL\VCL.exe`, `VCL-Setup.exe`, `VCL-Desktop-Portable.zip`, `SHA256SUMS.txt`.

`-SkipTests` and `-SkipSetup` leave a part out.

Two builds of the same sources give the same `VCL.exe` and the same portable ZIP. `VCL-Setup.exe` differs from one build to the next: publish the file that was tested, do not build it again.

## Tests

| | |
|---|---|
| `dotnet run --project tests\VCL.Tests -c Release` | the logic, on made-up game folders under `tests\run` |
| `node tests\ui.mjs` | the real window, never shown. `shots` adds pictures in `reports\screenshots`. `VCL_EXE` names another `VCL.exe` |
| `powershell -File tests\setup.ps1` | installs, updates and removes the real `VCL-Setup.exe` in a test folder, then checks that nothing is left |
| `powershell -File tests\wizard.ps1` | the pages of the setup and of the removal, clicked on a hidden desktop |
| `powershell -File tests\window.ps1`, `tests\desktop.ps1` | the frame: buttons, edges, size, whole screen, no WebView2 |
| `node tests\portable.mjs FOLDER` | a copy unpacked from the portable ZIP |
| `node tests\update.mjs archive\|locked\|setup NEW-DIST NEW-VERSION` | a real update from the button to the new version that opens by itself; `locked` makes it fail and expects the old version back. `NEW-DIST` is the `dist` of a build with a higher version |
| `node tests\measure.mjs` | times, memory and processor |
| `tests\VCL.Look` | pictures of the real window, never shown |
| `python tests\make_vectors.py` | records the answers of the Python service again |

No test looks for the real game: `VCL_DESKTOP_SEARCH` limits the search, `VCL_DESKTOP_DATA` moves the data.

## A new version of VCL

Build the package and run `make_payload.py` (step 2 above); set the same version in `Directory.Build.props`; read what changed in `serve.py` and `studio_bridge.py`, copy them in `tests\original`, record the vectors again, and run every test.

Variables for the tests and for trying things: `VCL_DESKTOP_DATA` (folder of the data), `VCL_DESKTOP_SEARCH` (where to look for the game), `VCL_DESKTOP_UPDATES` (a file with a list of releases: the page says TEST DATA), `VCL_DESKTOP_TEST=1` (the window is cloaked: Windows paints it and never shows it; dialogs are answered by a file).
