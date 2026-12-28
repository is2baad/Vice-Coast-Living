# What Windows may say, and why

**`VCL.exe` and `VCL-Setup.exe` are not signed.** A signature needs a certificate that the project does not have. Windows says so, and it is right to.

- **"Windows protected your PC" (SmartScreen).** It appears for programs that are new and not signed. Before you go further, compare the file with the SHA-256 published on the page of the release (`Get-FileHash VCL-Setup.exe` in PowerShell, or Updates > "Check a file you downloaded" in a VCL Desktop you already have). If it is another one, delete the file.
- **"Unknown publisher".** The name is2baad is written in the properties of the file; without a signature, nothing proves it.
- **An antivirus may hold the file** for a check, or refuse it. Do not turn your protection off. Tell the project, with the name of the detection.
- **Smart App Control** (Windows 11, when it is on) can block programs that are not signed, with no way to go on. The Studio in the ZIP of the mod still works there with Python.

No administrator rights are asked. If a "VCL" asks for them, it is not this one.
