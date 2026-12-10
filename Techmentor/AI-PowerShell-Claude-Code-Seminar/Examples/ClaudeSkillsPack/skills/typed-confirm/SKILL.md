---
name: typed-confirm
description: Use for any destroy, delete, reset or bulk change. Show exactly what will be affected, then make the operator type the target's name to go ahead.
---

# Typed confirmation for anything destructive

## What I want Claude Code to do

1. Before a destructive step, LIST what it will affect (resources in the group,
   users in the batch, files in the folder) and the count.
2. Ask the operator to type the exact name of the target (the resource group, the
   subscription, the word DESTROY plus the name). Anything else cancels.
3. Do not offer `-Force` to skip it in the menu. Headless mode must pass the name
   as a parameter, which is still a typed confirmation.
4. Re-check the fence just before acting (tags, locks, scope), not only at the start.
5. Log who confirmed, what they typed, and what was removed.
6. Claude (you) never types the confirmation. Hand the step back to me.
