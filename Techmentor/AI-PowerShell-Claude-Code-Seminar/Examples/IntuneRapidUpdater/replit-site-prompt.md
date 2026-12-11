# Replit Prompt — Intune Rapid Updater Landing Page

Paste everything inside the fenced block below into a fresh Replit project (use the **HTML, CSS, JS** template or **Static** template — no backend needed). Then upload an app screenshot to `/screenshots/app.png` and replace the two URL placeholders with your real GitHub repo + releases URLs.

---

````
Build a single-page marketing and download website for a free IT tool called "Intune Rapid Updater" (IRU). The site will be hosted on Replit as a static site — plain HTML, CSS, and a tiny bit of vanilla JavaScript. Use Tailwind CSS via CDN for styling. No build step, no backend, no frameworks.

## What the tool is (use this verbatim in the site copy)
Intune Rapid Updater is a free Windows desktop app for Microsoft Intune administrators and MSP techs. It accelerates app deployment troubleshooting by running three commands in one click and showing live install activity inside the app window. Built with Electron, ships as an MSI, MIT licensed, works on Windows 10 and Windows 11 Intune-enrolled devices.

The three things it does:
1. Restarts the IntuneManagementExtension service — flushes in-memory cool-down state so the next sync runs immediately
2. Triggers every PushLaunch scheduled task under \Microsoft\Windows\EnterpriseMgmt\ — pulls newest policy from the Intune service
3. Live-tails C:\ProgramData\Microsoft\IntuneManagementExtension\Logs\AppWorkload.log inside the app window with a customizable regex filter

The result: instead of waiting 30+ minutes for Intune's natural cool-down cycle, admins see app install attempts land within 30–60 seconds.

## Visual identity (MATCH THE APP — this is critical)
- Dark premium theme. Body background near-black (#0b0b14) with subtle radial gradients in indigo at the edges.
- Indigo brand gradient: linear-gradient(135deg, #6366f1, #8b5cf6). Use for the logo, primary CTA buttons, and section accents.
- Typography: Inter for body and headings (load from Google Fonts), JetBrains Mono for code snippets and terminal-style elements.
- Cards: panel background #161629, border #262644, border-radius 12px, subtle box-shadow.
- Text colors: primary #e8e8f5, dimmed #9494b8.
- Accent colors: amber #f59e0b for warnings/notes, green #10b981 for success indicators, red #ef4444 for errors.

## Logo (generate as inline SVG)
An indigo gradient rounded square (border-radius ~18% of size) with bold white "IRU" lettering centered on a single line. Use this as both the favicon (32x32) and the hero logo (128x128 or larger). The gradient should go from #6366f1 top-left to #8b5cf6 bottom-right at 45 degrees. The letters "IRU" should be Inter Bold or Segoe UI Bold, white, with subtle drop shadow for legibility.

## Page sections (single page, top to bottom)

### 1. Top nav bar (sticky)
- Left: IRU logo (small, 32px) + text "Intune Rapid Updater"
- Right: anchor links to #features, #download, #how-to-use, #github + a small "Download" pill button

### 2. Hero section
- Large IRU logo (128x128 minimum)
- H1: "Intune Rapid Updater"
- Subhead: "Force Intune app updates and watch them land — live, in one click."
- One-line description: "A free desktop tool for Intune admins. Three commands. One click. Real-time AppWorkload.log streaming."
- Two CTA buttons side by side:
  - Primary (indigo gradient): "Download MSI" → MSI_DOWNLOAD_URL
  - Secondary (outlined): "View on GitHub" → GITHUB_REPO_URL (include a GitHub icon SVG)
- Pill row below buttons: "Free", "Open Source", "MIT License", "Windows 10/11"
- Subtle animated background: radial indigo glows at top-right and bottom-left, very low opacity

### 3. The Problem (section #features)
Heading: "Why this exists"
Two-column layout. Left column body copy:
"Intune's default app deployment cycle includes cool-down windows that can delay installs by 30+ minutes after a policy change. When you're troubleshooting why an app isn't landing on an endpoint, that wait kills your debugging loop. IRU breaks the cycle in one click and shows you exactly what the IntuneManagementExtension is doing — without you leaving the app."

Right column: animated terminal preview (styled <pre> block with rotating sample log lines via JS setInterval — show realistic AppWorkload.log entries with timestamps, "Install command", "install completed", "Detection state" highlighted in amber).

### 4. What it does (3 step cards)
Section heading: "Three commands. One click."
Three cards in a responsive grid (3 cols desktop, 1 col mobile). Each card:
- A number badge (1, 2, 3) in a small indigo-tinted square
- An SVG icon (refresh-cw / radio-tower / terminal-square — use Lucide-style line icons inline)
- Card title
- Card body (1-2 sentences)
- A small "code" footer in JetBrains Mono showing the relevant PowerShell snippet

Card 1 — "Restart IME service"
Body: "Clears the in-memory cool-down so the next sync runs immediately instead of in 30 minutes."
Code: Restart-Service -Name IntuneManagementExtension -Force

Card 2 — "Trigger device sync"
Body: "Fires every PushLaunch scheduled task under EnterpriseMgmt to pull the newest policy."
Code: Get-ScheduledTask -TaskPath '\Microsoft\Windows\EnterpriseMgmt\*\' -TaskName 'PushLaunch' | Start-ScheduledTask

Card 3 — "Watch the log live"
Body: "Filtered live tail of AppWorkload.log inside the app window. Install hits and detection state highlighted in amber."
Code: Get-Content $log -Tail 0 -Wait | Select-String -Pattern $filter

### 5. Screenshot section
Heading: "See it working"
Place an <img src="screenshots/app.png" alt="Intune Rapid Updater UI"> inside a styled browser-window frame mockup (three colored dots top-left: red/yellow/green, dark title bar, then the image). If the image doesn't load, show a placeholder div with "Screenshot coming soon" text. Add caption below: "Dark indigo UI with live terminal panel — three step states, editable regex filter, real-time AppWorkload.log stream."

### 6. How to use (section #how-to-use)
Heading: "Three steps to deploy on your fleet"
Numbered list (1-2-3), each step as a row:
1. **Install the MSI on the endpoint.** Push via Intune (wrap with Microsoft Win32 Content Prep Tool), Group Policy, or manual install. Per-machine install requires admin (Intune handles this as SYSTEM).
2. **Elevate the machine.** IRU's executable is intentionally manifested as `asInvoker` — it does NOT trigger UAC on launch. Elevate via your existing PAM workflow (Admin by Request, LAPS, etc.) before running it. This design lets IRU pass strict WDAC, AppLocker, and Smart App Control policies that block unsigned exes requesting elevation.
3. **Right-click → Run as administrator → click Force Update Now.** Within 30–60 seconds you'll see install command activity in the live log panel.

### 7. Built for locked-down environments (callout card with amber accent)
Heading: "Designed for enterprise endpoint policies"
Body: "IRU was built specifically to coexist with Microsoft Defender for Endpoint, AppLocker, WDAC in enforce mode, Admin by Request, and Smart App Control. The exe manifest requests no elevation. The PowerShell child processes inherit whatever rights the parent has. You control elevation outside the app via your existing privilege management toolchain. If your environment requires signed binaries to launch, code-sign the MSI with your own certificate before deployment — the source is open."

### 8. Use cases (bullet list, 4-5 items, with icons)
Heading: "When you'd use it"
- Troubleshoot why an Intune Win32 app isn't deploying to a specific endpoint
- Force-update a policy change without waiting 30+ minutes for the natural cool-down
- Show end-users real-time install activity when they call the helpdesk
- Validate Intune detection rules and assignment groups in seconds, not minutes
- Demo Intune app deployment behavior live during training or customer presentations

### 9. Download section (section #download)
Heading: "Download"
A large card with:
- Latest version badge (placeholder text "v1.1.3 — Latest")
- Download MSI button (primary, large)
- "Releases & changelog" link → GITHUB_REPO_URL/releases
- Below the button, small print: "Detection rule for Intune: file exists at C:\Program Files\Intune Rapid Updater\Intune Rapid Updater.exe"
- Below that: a copy-to-clipboard code block showing the Win32 Content Prep Tool command:
  IntuneWinAppUtil.exe -c <distFolder> -s "Intune Rapid Updater 1.1.3.msi" -o <outFolder>

### 10. GitHub / contributing section (section #github)
Heading: "Source code & contributing"
Two-column card:
Left:
- GitHub icon
- Repo URL as a link
- "MIT License — fork it, modify it, ship it in your org. Pull requests welcome."
- Issues link: GITHUB_REPO_URL/issues

Right (build instructions in JetBrains Mono code block):
```
git clone GITHUB_REPO_URL
cd intune-rapid-updater
npm install
npm run dist
```

### 11. About / Credits
Heading: "Who built it"
Single card:
- "Built by Dave Kawula — Microsoft MVP (Cloud and Datacenter Management), Principal Consultant at TriCon Elite Consulting."
- Brief one-liner: "Forty-something things deployed across hundreds of endpoints, frustrated enough to write IRU one weekend."
- Links (placeholder URLs): personal site, LinkedIn, Twitter/X

### 12. Footer
- Left: small IRU logo + "Intune Rapid Updater"
- Center: "© 2026 Dave Kawula. MIT License."
- Right: small GitHub icon link
- Subline (centered, dimmed): "Not affiliated with Microsoft. Intune is a trademark of Microsoft Corporation."

## Technical requirements
- Single `index.html` file at project root with everything inline or via CDN
- Tailwind via CDN: <script src="https://cdn.tailwindcss.com"></script>
- Google Fonts: Inter (400/500/600/700) and JetBrains Mono (400/500)
- All external links open in new tab with rel="noopener noreferrer"
- Mobile responsive — sections collapse to single column under 768px
- Smooth scroll on anchor links (CSS scroll-behavior: smooth)
- Subtle scroll-triggered fade-in animations using IntersectionObserver (no animation libraries)
- Replace these placeholder strings throughout:
  - GITHUB_REPO_URL → https://github.com/dkawula/intune-rapid-updater
  - MSI_DOWNLOAD_URL → https://github.com/dkawula/intune-rapid-updater/releases/latest/download/Intune.Rapid.Updater.1.1.3.msi
- Lighthouse-friendly: include meta description, og:image (use the IRU logo SVG converted to PNG placeholder path /og-image.png), favicon link
- No external JS libraries except Tailwind. Vanilla JS only for scroll animations and the rotating terminal preview.

## Accessibility
- All interactive elements keyboard-focusable with visible focus rings (indigo outline)
- Sufficient contrast ratios — body text on dark bg must hit WCAG AA
- Alt text on every image
- Semantic HTML (header/nav/main/section/footer)
- aria-labels on icon-only buttons

## Deliverable
Output the complete `index.html` file ready to commit. Then also output a short `README.md` for the Replit project explaining how to update the version number, MSI URL, and screenshot path.

Make it look like a tool a senior IT admin would actually trust and download. Sysinternals-level polish, but with modern indigo-dark aesthetics instead of mid-2000s gray.
````

---

## Placeholders you'll fill in after Replit generates the site

| Placeholder | Replace with |
|---|---|
| `GITHUB_REPO_URL` | Real GitHub repo URL once you push the source |
| `MSI_DOWNLOAD_URL` | GitHub Releases asset URL — looks like `https://github.com/{user}/{repo}/releases/latest/download/Intune.Rapid.Updater.1.1.3.msi` |
| `screenshots/app.png` | Upload a real screenshot of the running app (the dark UI with the terminal output is perfect) |
| Personal/LinkedIn/X URLs | Your real social links in section 11 |

## GitHub repo setup checklist (before you publish the site)

1. Create public repo: `dkawula/intune-rapid-updater`
2. Push the contents of `_ClaudeDevelopment\IntuneRapidUpdater\` (everything except `node_modules/`, `dist/`, and `releases/` — add those to `.gitignore`)
3. Create a `.gitignore` if missing:
   ```
   node_modules/
   dist/
   *.log
   .DS_Store
   ```
4. Upload `releases/Intune Rapid Updater 1.1.3.msi` as a **GitHub Release** asset (so the MSI URL in the prompt resolves correctly). Tag it `v1.1.3`.
5. Add an MIT `LICENSE` file at the repo root.
6. The repo's own `README.md` can be a copy of what's already in the project folder.

## After Replit generates the site

1. Deploy it (Replit auto-publishes static sites to a `*.replit.app` subdomain — free tier)
2. Optionally point a custom domain (e.g. `intune-rapid-updater.com`) at the Replit deployment
3. Add the live site URL to the GitHub repo's About section
4. Done — free tool, public landing page, source on GitHub.
