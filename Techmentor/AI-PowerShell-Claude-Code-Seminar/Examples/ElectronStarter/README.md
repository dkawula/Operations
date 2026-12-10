# ElectronStarter: a desktop front end over your PowerShell kit (Lab 11)

![Kit Console](docs/kit-console.png)

The pattern every showcase tool in the seminar follows: **the script came first, the module and
tests second, the window last.** The window holds no logic. Every button runs your kit's headless
mode and shows the JSON it returns.

```
 Electron window ──(3 functions via preload)──> main.js ──> bridge.js ──spawn(pwsh, [args])──> YourKit.ps1 -Action X -OutputFormat Json [-WhatIf]
```

| File | What it does |
|---|---|
| `SampleKit/SampleKit.ps1` | A tiny kit in the seminar shape: guided menu with no parameters, `-Action` + JSON for front ends, `-WhatIf`, a typed `-ConfirmName` for the destructive action, JSON-lines log. Manages a **simulated** lab, so it runs anywhere |
| `app/bridge.js` | The only code that touches PowerShell. Validates the action, parameter names and values, adds `-WhatIf` unless you switched to live, and spawns pwsh with an argument **array** (no command string, no injection) |
| `app/main.js` | Electron main process. Only actions listed in `actions.json` can run, with only their listed parameters |
| `app/preload.js` | Gives the window exactly three functions. No Node, no file system, no shell (`contextIsolation`, `sandbox`) |
| `app/index.html`, `renderer.js` | Buttons from `actions.json`, a WhatIf/live switch, results as a table (text only, never HTML), raw JSON and the exact pwsh arguments |
| `app/actions.json` | The menu: name, label, parameters, `changes`, `destructive` |
| `test/bridge.test.js` | 7 tests: WhatIf by default, injection refused, typed name required, and real pwsh round trips |

## Run it

```powershell
cd $HOME/Seminar/Kit/Examples/ElectronStarter
npm install            # downloads Electron (about 100 MB, once)
npm test               # 7 bridge tests, no window needed
npm start              # opens the Kit Console on the simulated lab
```

## Point it at YOUR kit

1. Give your kit a headless mode (skill: `menu-and-headless`): `-Action <Name>`, `-OutputFormat Json`,
   no prompts, objects out, exit code 1 on failure, `-WhatIf` on anything that changes state.
2. List its actions in `app/actions.json`. Mark the ones that change things (`"changes": true`) and the
   destructive ones (`"destructive": true`, which then need the typed name).
3. Start it with your kit: `$env:KIT_PATH = 'C:\path\to\YourKit.ps1'; npm start`

## The rules it keeps

- WhatIf is the default. Live mode is a visible switch, and the banner turns red.
- Destructive actions need the name typed in the window **and** the kit checks it again.
- The window can't run anything that isn't in `actions.json`.
- Kit output is shown as text, never rendered as HTML.
