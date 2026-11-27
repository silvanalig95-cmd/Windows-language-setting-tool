# KB screenshots

Annotated pictures of the Language Profile window for the KB article: numbered red frames with short
labels. The article explains each number under its picture.

| File | Shows |
|---|---|
| `figure-1-launcher.png` | The launcher console while the tool starts |
| `figure-2-configure.png` | Step 1: the Configure tab |
| `figure-3-preview.png` | Step 2: the preview |
| `figure-4-confirm.png` | Step 3: the confirmation |
| `figure-5-restart.png` | Step 4: restart required |
| `figure-6-status.png` | The Status tab |

These are not captures from Windows. They are rendered in Chromium from the window layout in
`LanguageProfile.ps1` (the XAML colours, controls and texts). The readiness, preview, status and result
texts are the engine's real output for a simulated company PC with example accounts (`CONTOSO\j.doe`).
Replace them with real captures whenever convenient.

## Rebuilding after a change to the window

Requires PowerShell 7 (`pwsh`), Python 3 and Node with Playwright (Chromium). From the repository root:

```
pwsh -NoProfile -File docs/kb-screenshots/source/gen.ps1 -Path LanguageProfile.ps1 -Out docs/kb-screenshots/source/lines.json
python3 docs/kb-screenshots/source/build.py
NODE_PATH=$(npm root -g) node docs/kb-screenshots/source/shot.js
```

- `gen.ps1` runs the engine on the simulated PC and writes the texts to `lines.json`.
- `build.py` writes one HTML page per screen to `html/`.
- `shot.js` renders them to `png/` (plain) and `png-ann/` (annotated). The frames and labels are
  defined in the `ANN` table at the top of `shot.js`.
- Copy the files from `png-ann/` over the `figure-*.png` files here.
