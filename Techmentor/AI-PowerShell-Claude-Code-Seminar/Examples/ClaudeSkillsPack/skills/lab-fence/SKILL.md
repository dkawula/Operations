---
name: lab-fence
description: Use for any Azure, Entra or tenant work. Keep everything inside the lab's own resource group and VNet, gate deletes, and refuse anything that looks like production or a customer.
---

# Fence the lab off from production

## What I want Claude Code to do

1. All Azure work lives in ONE new resource group whose name contains `lab`
   (for example `rg-seminar-lab`), tagged `createdBy=<kit>` and `purpose=training`.
2. The lab gets its OWN VNet in a private range (for example 10.250.0.0/16).
   Never peer it to anything.
3. Before any build or delete, call a fence check (`Assert-...Fence`) that refuses when:
   - the group is not tagged as ours,
   - the group has a resource lock,
   - any VNet in it has a peering.
4. Before deploying, show me the signed-in subscription and make me TYPE its name.
   Keep a deny list of production and customer subscription names and refuse those.
5. Before a delete, list what is inside the group, then ask for a typed confirmation.
6. Any REST/ARM write must target a URL inside the lab group, or it is refused and logged.
7. Scope every role assignment to the lab group. Never to a subscription.
8. Add deny rules to `.claude/settings.json` for every delete, lock removal and peering
   command, so even you (Claude) cannot run them.

## Why

A cached `az` login once pointed at a customer subscription. The typed-name gate
is the only thing that stopped a lab build landing there.

## Done means

A Pester test proves the fence refuses an untagged group, a locked group, a peered
VNet and a deny-listed subscription. Removing the fence makes those tests fail.
