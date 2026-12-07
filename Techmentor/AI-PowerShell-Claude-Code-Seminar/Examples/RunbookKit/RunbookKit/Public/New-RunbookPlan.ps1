function New-RunbookPlan {
    <#
    .SYNOPSIS
        Step 1 of 3. Read-only: works out exactly what the runbook would change and saves it as a plan file.
        With -WhatIf it lists the targets it found and writes no plan file.
    .EXAMPLE
        New-RunbookPlan -RunbookPath .\runbooks\Disable-StaleComputers.psd1 -OutputPath .\plans
    .EXAMPLE
        New-RunbookPlan -RunbookPath .\runbooks\Disable-StaleComputers.psd1 -OutputPath .\plans -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$RunbookPath,
        [Parameter(Mandatory)] [string]$OutputPath
    )
    $rb = Import-PowerShellDataFile -Path $RunbookPath
    $handler = Get-RunbookHandler -Name $rb.Handler
    $targets = @(& $handler.Discover -Parameters $rb.Parameters)

    if ($targets.Count -gt [int]$rb.MaxTargets) {
        throw "Plan would touch $($targets.Count) targets; this runbook allows at most $($rb.MaxTargets). Narrow the scope or raise MaxTargets in a reviewed change."
    }

    $plan = [pscustomobject]@{
        PlanId               = [guid]::NewGuid().ToString()
        Runbook              = $rb.Name
        Handler              = $rb.Handler
        CreatedBy            = Get-CurrentOperator
        CreatedAt            = Get-RunbookTimestamp
        ApprovalExpiresHours = [int]$rb.ApprovalExpiresHours
        RequireTwoPerson     = [bool]$rb.RequireTwoPerson
        Targets              = $targets
        Hash                 = $null
        ApprovedBy           = $null
        ApprovedAt           = $null
        ApprovedHash         = $null
    }
    $plan.Hash = Get-PlanHash -Plan $plan

    $file = Join-Path $OutputPath "plan-$($plan.PlanId).json"
    if (-not $PSCmdlet.ShouldProcess($file, "Save plan: $($targets.Count) target(s): $((@($targets.Name) | Select-Object -First 10) -join ', ')")) {
        return $plan    # -WhatIf: show what would be planned, write nothing
    }
    $null = New-Item -Path $OutputPath -ItemType Directory -Force
    $plan | ConvertTo-Json -Depth 6 | Set-Content -Path $file -Encoding UTF8
    Write-Information "Plan $($plan.PlanId): $($targets.Count) target(s). Review $file, then have someone else run Approve-RunbookPlan." -InformationAction Continue
    Get-Item $file
}
