# What VCL Desktop is made of

Everything below is an official release. Nothing is downloaded by the program or by its installer.

## Inside the program

| What | Version | From | Licence |
|---|---|---|---|
| VCL: the mod, and VCL Studio | 0.1.3 | this project, copied unchanged into `payload` | GPL-3.0-or-later, see `payload/licences` |
| three.js, inside VCL Studio | r160 | threejs.org | MIT |
| .NET runtime (`microsoft.netcore.app.runtime.win-x64`) | 10.0.16 | nuget.org, Microsoft | MIT |
| WPF (`microsoft.windowsdesktop.app.runtime.win-x64`) | 10.0.16 | nuget.org, Microsoft | MIT; a few native files of Microsoft (`D3DCompiler_47_cor3.dll`, `vcruntime140_cor3.dll`, `wpfgfx_cor3.dll`, `PresentationNative_cor3.dll`, `PenImc_cor3.dll`) are redistributed under Microsoft's own terms |
| WebView2 SDK (`Microsoft.Web.WebView2`) | 1.0.4443.33 | nuget.org, Microsoft | BSD-style, see `WebView2-LICENSE.txt` |

The texts are in `payload/licences/third-party`, and behind "About and credits" in the program.

## Used, not included

| What | Version | From |
|---|---|---|
| WebView2 Evergreen Runtime, part of Windows 11 and of most Windows 10 | the one of the computer | Microsoft |
| VISE, for the mod only | 0.9.7 or later | the player installs it |

## To build

| What | Version | From | Licence |
|---|---|---|---|
| .NET SDK | 10.0.405 | builds.dotnet.microsoft.com | MIT and .NET Library licence |
| Inno Setup | 7.1.1 | github.com/jrsoftware/issrc | Inno Setup licence. The part of it that is inside `VCL-Setup.exe` keeps its notices |
| Node.js, Python | 22, 3.8 or later | only for the tests | |

The SDK also restores `microsoft.aspnetcore.app.runtime.win-x64` 10.0.16 (MIT) by itself for a self-contained build; nothing of it is in the program.

## Fingerprints of the packages

SHA-256 of the `.nupkg` files used:

```
a570cb0767db31c525040c4f889aa32cedbd71ff92d5fc2e0e98b85f9530d44b  microsoft.web.webview2.1.0.4443.33.nupkg
e5ecd16b22cc7e7268a7974845e343f893749e17d60a0c5af3913401c534bcfc  microsoft.netcore.app.runtime.win-x64.10.0.16.nupkg
78f2004aa778cd044cdcb0250b4d389ff12c5263eb3be856dd2db9991bd4ecb2  microsoft.windowsdesktop.app.runtime.win-x64.10.0.16.nupkg
063a62b6b69c8c7bcbaf06cb3fdd3679a804724d00745c57dc624637ee88d97c  microsoft.aspnetcore.app.runtime.win-x64.10.0.16.nupkg
8a5a6711c3766a6e5fb74f280ba0e3551e719ce94538d901fdbd1f8f9920b3f0  innosetup-7.1.1-x64.exe
```

The SDK archive was compared with the SHA-512 that Microsoft publishes in its list of releases.
