---
name: test-rings
description: Use when deciding how to test a change to infrastructure code. Move outward through safe rings, from mocks to throwaway environments, before anything real.
---

# Test rings: from mocks to the real thing

## What I want Claude Code to do

Test in this order and tell me which ring we are in:

1. **Ring 0, Pester with mocks.** No real calls. This is where Claude runs tests.
2. **Ring 1, simulated -WhatIf run** with stubbed az/Graph/AD (see whatif-first).
3. **Ring 2, Windows Sandbox** for anything that touches the local machine.
4. **Ring 3, Hyper-V VM with a checkpoint**: run it, check it, roll back.
5. **Ring 4, a throwaway Azure resource group** inside the lab fence, deleted after.
6. **Production**: only by me, from an approved plan.

Rules: never skip a ring because "it is a small change". Claude runs rings 0 and 1;
I run rings 2 and up and paste back the results.
