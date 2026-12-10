# A runbook is DATA. It names a handler (code that ships with the kit) and its settings.
# Nobody, human or AI, can sneak new code in through a runbook file.
@{
    Name                 = 'Disable stale computer accounts'
    Handler              = 'StaleComputer'
    Parameters           = @{
        InactiveDays         = 90
        IncludeNeverSignedIn = $true    # lab computer objects have never signed in: count them as stale
        SearchBase           = 'OU=Workstations,DC=claude,DC=lab'   # your lab's domain
    }
    MaxTargets           = 25        # blast radius: refuse to plan more than this
    ApprovalExpiresHours = 24        # an approved plan goes stale after this
    RequireTwoPerson     = $true     # the approver must not be the person who made the plan
}
