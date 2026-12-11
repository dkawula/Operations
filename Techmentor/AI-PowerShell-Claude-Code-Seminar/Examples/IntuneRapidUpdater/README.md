# Intune Rapid Updater

One-click Intune app update accelerator. Runs three commands and shows the live `AppWorkload.log` tail inside the window so the admin (or end-user via Company Portal) can see install activity without leaving the app.

## What it does

1. **Restart IME service** — `Restart-Service IntuneManagementExtension -Force` (flushes in-memory cool-down state)
2. **Trigger device sync** — fires every `PushLaunch` scheduled task under `\Microsoft\Windows\EnterpriseMgmt\*\`
3. **Watch the log** — live tail of `C:\ProgramData\Microsoft\IntuneManagementExtension\Logs\AppWorkload.log`, regex-filtered

## ⚠️ Elevation flow

The app's exe manifest is **`asInvoker`** — no built-in UAC prompt — so it passes strict WDAC / AppLocker / Admin-by-Request policies that reject unsigned exes requesting elevation.

You're expected to control elevation **outside** the app:

1. Trigger **Admin by Request** for the **whole machine** (machine-wide elevation session, not per-app).
2. Right-click the **Intune Rapid Updater** shortcut → **Run as administrator**. Because your AbR session has already granted admin rights, no UAC prompt appears.
3. The elevation pill in the top-right of the app turns green when running with admin rights. The three PS commands then succeed.

If you launch the app without elevating first, it will still open and tail the log fine, but step 1 (Restart-Service) and step 2 (Start-ScheduledTask) will return Access Denied — output will surface in the terminal panel.

## Run from source

```powershell
cd "C:\Users\DaveKawula\OneDrive\_ClaudeDevelopment\IntuneRapidUpdater"
npm install
npm start
```

## Package for Company Portal (MSI installer)

```powershell
npm run dist
```

Output lands in `dist/` (latest build only). A `postdist` hook also copies the freshly-built MSI into `releases/`, which is the **permanent archive** — every shipped version stays there indefinitely. Don't manually clear `releases/`; that's the historical record.

Wrap the resulting `.msi` in an `.intunewin` with the Microsoft Win32 Content Prep Tool and assign via Intune -> Apps -> Windows.

**Detection rule suggestion:** file exists at `C:\Program Files\Intune Rapid Updater\Intune Rapid Updater.exe`, or by MSI ProductCode.

## Default filter

```
Win32App|Install command|install completed|Detection state|App with Id
```

Vendor-agnostic — captures install activity for any Intune Win32 deployment (Dynamic Air, TriCon, anything else). Edit the filter box in the UI to narrow it to a specific app name or Intune app GUID. Leave blank to see everything.
