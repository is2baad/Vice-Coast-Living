# VCL Desktop: how it is made, and why

One program for one player: `VCL.exe`. It shows the real VCL Studio, keeps the player's projects, installs the mod in the game, makes copies and brings them back. No server, no Python, no terminal, no account, no statistics.

```
VCL.exe  (.NET 10, WPF, self-contained, x64)
 |- the window: title bar, rail, last place           src/VCL.Desktop/MainWindow.*
 |- two WebView2 controls, one private profile        src/VCL.Desktop/Host.cs
 |    |- the pages: Home, My Projects, Backups...      src/ui            https://studio.vcl.example/desktop/
 |    '- VCL Studio, the published files unchanged     payload/studio    https://studio.vcl.example/
 '- the work, without a window                         src/VCL.Core
      |- Desk             the calls a page may make, each one checked
      |- StudioService    what serve.py answered         GameLink  the exchange file (studio_bridge.py)
      |- ModInstaller     Install-VCL.ps1                DataBackups, LibraryCopies
      '- Updates, Diagnostics, GameFolder, Programs, Json
VCL-Setup.exe  (Inno Setup)  copies the program, then asks VCL.exe to install the mod
```

## The choices

**C#, .NET 10, WPF, WebView2.** The Studio is a web page with WebGL: it needs a browser engine, and WebView2 is already on Windows 11. The program carries its own .NET, so that the player installs nothing.

**The pages of the application are web pages too.** The window's frame and rail are WPF, visible at once. Home, My Projects and the others are local HTML, for three reasons: they look like the Studio because they use the same kind of style; they use the Studio's own modules (`library.js`, `vcl-project.js`, `vcl-share.js`), so that a project is checked, named, drawn and exported by one code; and the projects live in the browser storage of the Studio, which only a page of the same origin can read.

**No local server, not even a port.** The Studio keeps projects in the storage of its *origin*, and a port is part of an origin: with a free port chosen at each start, the projects would seem lost. So both views show one invented address, `https://studio.vcl.example` (`.example` is reserved, it can never exist on the Internet), and the program answers every request itself (`WebResourceRequested`). No port can be busy, and no other program can speak to the service. **This address must never change**: the projects of the players are kept under it.

**The Studio is not modified.** Its files are those of the package, compared by hash. `src/ui/studio-adapter.js` runs beside them: it changes four help texts that speak of Python, tells the window the name of the plan, opens a project when asked, hands over a copy of the library, and stills three endless background movements of the Studio, which used 44 % of a processor core at rest.

**The credits are the project's own `CREDITS.md`**, shown as it is by `about.js`: nothing to copy by hand, nobody left out. `Requirements.cs` says what is found, too old or missing; it never downloads.

**One version number.** VCL Desktop and the mod it carries have the same version; `build.ps1` refuses anything else.

**The mod is installed by the program, not by the setup.** `VCL-Setup.exe` calls `VCL.exe --install-mod`. One installer, tested once, with the files and rules of the ZIP's own (`vcl-installed.json`, `vcl-installing.json`, `vcl-backup-*`): either can continue the work of the other, and a test runs both on the same folder.

## Security

- **The pages reach nothing.** Every request of both views ends in the program; another origin gets 403, whatever it is. The content security policy of the Studio is sent with every page. Navigation elsewhere, new windows, external programs and every permission are refused.
- **The bridge** (`Desk.cs`) is a closed list of named calls. None runs a program, none takes a command, none reads or writes a path given by a page, except "use this folder as the game", which must hold VISE. Files come from Windows' own dialogs. The Studio's view has no access to it: it can only say its state and hand over copies.
- **Links** open in the player's browser, on a click, and only from the list in `Links.cs`, https only. The player's guide is a file of the program, opened the same way.
- **Writing for the game** happens only while the game is known to be closed. "I could not tell" counts as running.
- **Host objects** and, in the published build, **developer tools** are off. The browser profile is VCL's own; no personal profile is touched. Crash reports are not sent to Microsoft. The SmartScreen setting of WebView2 is left as it is.
- **The only connections** are to GitHub: the check for updates (`api.github.com`, on a click, or once a day when the player said yes), and the download of a new version, on a click.
- **An update** (`Updates.cs`, `SelfUpdate.cs`, `Relay.cs`): the page names neither a file nor a version. The program takes the newest release of the chosen channel, never an older one, from the address of the project, and keeps the file only if its size and its SHA-256 are those GitHub gives. It compares it again just before it closes. An installed copy is replaced by `VCL-Setup.exe`; a copy from the archive by the new `VCL.exe`, which checks every file against `files.sha256`, puts the old ones aside and brings them back if anything fails. The file carries the usual mark of a download, so that SmartScreen and the antivirus look at it. This proves that the file is the published one; it is not a signature.
- Variables such as `VCL_DESKTOP_DATA`, `VCL_DESKTOP_SEARCH`, `VCL_DESKTOP_TEST` exist for the tests. Who can set them can already run anything as this user.

## What is protected, and how

| What | How |
|---|---|
| Projects of the Studio | their usual storage, plus a copy by itself while the Studio is used: 30 files, a new one as soon as a project disappears |
| `vcl.json` | written whole beside, flushed, then moved in place; a copy before each change |
| Story saves | never written, except by a restore the player asks for, after a copy of the present ones. Their folder is never guessed |
| Files of the mod | the former version is kept whole; `vcl.luau`, which starts it, leaves first and returns last: stopped half way, VCL is off, never half new |
| Other mods, VISE, the game | only names of ours can be written or removed, whatever a damaged record says |

A restore copies the present state first and puts it back if a file fails.

## Where things are

| | |
|---|---|
| Program | `%LOCALAPPDATA%\Programs\VCL` |
| Projects, settings, copies, log | `%LOCALAPPDATA%\VCL Desktop` (`WebView2`, `Backups\Game`, `Backups\Library`, `Backups\Sent`, `Logs`, `settings.json`) |
| Portable copy | `Data` beside `VCL.exe`, while `portable.txt` is there |
| Former versions of the mod | `vcl-backup-*` in the folder of the game |

Uninstalling leaves the projects and the mod unless the player says otherwise, in two separate questions.

## What it does not do, and says

- Values, rents, tenants and works are inside the story saves, in a form of the game: My Properties does not show them.
- An update is not downloaded nor started by the program. It can compare a downloaded file with the fingerprint published by GitHub. That proves the file is the published one, not who made it: this needs a signature, and a key that only the owner can create and keep.
- VCL Runtime does not exist in this version: only VISE is recognised.
