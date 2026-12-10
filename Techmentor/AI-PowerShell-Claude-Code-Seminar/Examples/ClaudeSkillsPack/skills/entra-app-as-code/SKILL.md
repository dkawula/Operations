---
name: entra-app-as-code
description: Use when a script needs to sign in to Microsoft 365, Graph or Azure. Build the Entra app registrations from a config file, least privilege, no portal clicks.
---

# Entra app registrations as code

## What I want Claude Code to do

1. Describe every app in a `.psd1` config: name, purpose, delegated or app-only,
   the exact permissions, and any Azure role with its resource group.
2. Create them with a script, `-WhatIf` first. No portal clicks, so the setup is
   repeatable and reviewable in Git.
3. Least privilege: ask for `Read` scopes unless the task writes. Explain every
   permission in one line in the config.
4. App-only (unattended) apps use a CERTIFICATE with a short life (6 months), never a
   client secret in a file. Interactive admin apps use delegated sign-in with MFA.
5. Azure roles go on the lab resource group only (see the lab-fence skill).
6. Never print, log or commit a token, secret or certificate password.
   Grep the repo for `eyJ`, `ClientSecret`, `password\s*=` before you finish.
7. Every later script in the course signs in through these apps, not as a
   global admin.
