# VCL Desktop

The Windows application of Vice Coast Living: the VCL Studio in its own window, with your projects, your backups, and the installation of the mod in your own copy of the game. By is2baad | @i2b.

An unofficial fan project, not affiliated with Rockstar Games or Take-Two Interactive. GNU GPL version 3 or later.

- `docs/BUILDING.md`: how to build and test it
- `docs/ARCHITECTURE.md`: how it is made, and why
- `docs/STUDIO-SERVICE.md`: what replaces the Python service of the Studio
- `docs/WARNINGS.md`: what Windows says about a program that is not signed
- `payload/licences/VCL-DESKTOP-DEPENDENCIES.md`: what it is made with

Needs Windows 10 or 11 (x64) and the WebView2 Runtime. To play: your own copy of the game, with VISE 0.9.7 or later. Python and .NET are not needed.

## Known limits

- **Not signed**: Windows will probably warn you. See `docs/WARNINGS.md`.
- Tried by its author only, on one computer with Windows 11. Not tried: Windows 10, a computer without WebView2, screens at 125 % and more, a screen reader, antivirus programs.
- The installation, the way back and the removal were tried with `VCL.exe` on two copies of a real game folder (VISE 0.9.7). `VCL-Setup.exe` was tried on made-up folders only.
- The 3D view of the Studio draws without stopping: it keeps the processor and the graphics card at work while it is open.
- A version of VCL that was not put in place by an installer is shown as "VCL unknown", and the button says "Repair" even when it replaces another version.

## Privacy

No account, no statistics. The application connects to the Internet only to reach GitHub: to read the public list of releases, when you press "Check now" in Updates or once a day if you said yes to it (asked once, off until then), and to download a new version, when you press "Update". It downloads and installs nothing without that press.
Links open in your browser. Its projects, copies and settings are in `%LOCALAPPDATA%\VCL Desktop`, or in the folder `Data` beside `VCL.exe` for the portable copy.
