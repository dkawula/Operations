---
name: isolated-credentials
description: Use whenever a script signs in as a different identity, stores a secret, or generates passwords. Keep it isolated from my own sign-ins and out of the repo.
---

# Isolated identities and secrets

## What I want Claude Code to do

1. When a script must act as another identity (a service principal, a lab account),
   give it its OWN Azure CLI profile: set `$env:AZURE_CONFIG_DIR` to a kit folder for
   that session, and restore it after. Never log out of or change my real `az` login.
2. Store generated secrets in a per-user folder outside the repo
   (`$HOME/.<kit>/`), restricted to the current user. Add the folder to `.gitignore`.
3. Generate lab passwords randomly per lab (20+ characters). Never hard-code them,
   and never print them unless I ask (offer to copy to the clipboard instead).
4. Secrets are short-lived (days, not years) and every kit has a remove step that
   deletes the identity, its role assignments and the stored secret.
5. Prefer managed identity or certificate sign-in over a client secret.
6. Before finishing, grep the repo for tokens, secrets and passwords (see public-repo-scrub).
