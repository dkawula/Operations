# A runbook is DATA. It names a handler (code that ships with the kit) and its settings.
# Nobody, human or AI, can sneak new code in through a runbook file.
@{
    Name                 = 'Disable stale computer accounts'
    Handler              = 'StaleComputer'
    Parameters           = @{
        InactiveDays = 90
        SearchBase   = 'OU=Workstations,DC=lab,DC=local'
    }
    MaxTargets           = 25        # blast radius: refuse to plan more than this
    ApprovalExpiresHours = 24        # an approved plan goes stale after this
    RequireTwoPerson     = $true     # the approver must not be the person who made the plan
}
