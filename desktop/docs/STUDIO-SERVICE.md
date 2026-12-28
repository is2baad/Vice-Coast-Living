# The service of the Studio: every answer, and its test

`StudioService.cs` and `GameLink.cs` replace `studio/serve.py` and `tools/studio_bridge.py` of 0.1.0 inside the application. To know that they are the same, `tests/make_vectors.py` runs unchanged copies of the Python files (`tests/original`) and records what they answer; the C# must answer the same, and leave the same bytes in `vcl.json`.

- `rules.json`: 178 projects accepted or refused, their fingerprint, their packed form and back; 1,020 numbers; 26 texts that are not JSON.
The files of 0.1.0-rc2, rc3 and rc4 are the same.

- `talk.json`: a conversation of 273 steps with the real Python server: each status, each answer, and the file after each step.

Tests named below are in `tests/VCL.Tests` (`LinkTests`, `DeskTests`), or in `tests/ui.mjs` (the real window).

## Routes

| Request | Answer | Test |
|---|---|---|
| `GET /` and the files of the Studio | the file; `.html .css .svg` at the top, `.js` in `js`, `.js .txt` in `lib` | DeskTests: byte for byte, all of them |
| `GET /models/index.json` | `{"models":[]}`: this edition has no shapes of the game | DeskTests |
| `GET /js/edition-local.js` | a comment | DeskTests |
| any other name, `..`, `%2f`, `\`, hidden files, `backups` | 404 | DeskTests, 20 names |
| `GET /api/game` | `ok, link: 2, present, place (unset, missing, ok), running, projects, skipped, waiting, rev, waiting_rev` | talk |
| `POST /api/game` | a project, or `{project, base, force}`; 409 `stale` when the game exported that home since | talk, ui |
| `GET /api/remote`, `POST /api/remote` | homes at doors: `{target, size, project}` | talk |
| `GET /api/buildings`, `POST /api/buildings` | layouts: `{building, layout}` | talk |
| `GET /api/backups`, `?id=`, `POST /api/restore` | what earlier sends replaced; 10 for each home | talk |
| `PUT`, `DELETE` and others; a `POST` elsewhere | 405 | talk, DeskTests |
| `GET /desktop/*` | the pages of the application (new) | DeskTests, ui |

## Rules

| Rule | Test |
|---|---|
| A `POST` needs `X-VCL-Studio: 1` and a JSON body, else 403; a foreign `Origin` is 403 | talk, ui |
| More than 256 KiB, or nothing: 413 | ui |
| The game runs, or nobody can tell: 409, and nothing is written | talk; ui with a real program started from the folder |
| Refusals: `refused`, `bad_*`, `unknown_*`, `owned`, `no_report`, `other_property`, `twice`, `mixed`, `parties`: 400; unknown copy: 404; writing failed: 500 | talk |
| `vcl.json` over 64 KiB, a value of more than 1,024 elements, a text over 16 KiB: nothing written | talk |
| Unknown keys of the file stay as they are, and in their order | talk |
| Trial mode: the keys with `_trial` | talk |
| Damaged file: said, never replaced | talk |
| A dated copy before each write, 20 kept; new file complete before it takes the place of the old one | code; the copies are not compared one by one |
| The same lock file as the Python tools | code; not tested with both at the same time |
| No answer holds a path | the texts are written in the code |

## The differences, on purpose

1. **Two sentences.** The help for a damaged file names the Diagnostics page instead of TROUBLESHOOTING.md; two other refusals say what to do. The codes are the same.
2. **`Origin`.** serve.py asked for it on each `POST`. The browser control may not show it to the program: when it is there it must be ours, when it is not the request is still one of our own pages, since nothing else can reach the service.
3. **Copy names.** When ten copies of one home are made in one second, Python reused a number that a deletion had freed, so that the newest copy could sort as the oldest and be deleted next. Here the number always grows. Compared with the recorded answers, this does not show at one send a second.
4. **`HEAD`** is answered like `GET`.
