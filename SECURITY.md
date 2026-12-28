# Security

- The mod opens no connection. It reads and writes through VISE only: your save, `vcl.json`, the log.
- The Studio's server listens on 127.0.0.1, refuses other host names, serves a fixed list of file types from its own folder, and accepts a change only
  from its own page. It refuses to write while the game runs, and keeps what it replaces.
- A `.vcl` or `.json` file is data. It is read strictly and never run. A file that is too large, damaged or of a newer version is refused whole.
- The installer checks the package against `SHA256SUMS.txt`, writes only names of VCL's own files, keeps what it replaces, and removes only files it installed and nobody changed.
  It never changes your story saves and never looks for them. The uninstaller reads them only when you give it their folder, to copy it in the game folder, and asks you before it removes the mod.

`python studio/serve.py --check` tests the server. In the source repository,
`powershell -ExecutionPolicy Bypass -File tests\installer.ps1` tests the installer on a made-up folder.

**Download VCL only from its official repository** (its address is in the README). The release page gives the SHA-256 of the archive: [how to check it](INSTALLATION.md#is-the-archive-the-real-one).

## Report a problem

Please do not open a public issue for something that can harm users. Use the private report of the repository ("Security > Report a vulnerability"). Give the version, the steps and the smallest file that shows it, without personal data. This is a hobby project: an answer can take days.
Only the latest version is supported.
