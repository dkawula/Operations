function Get-RunbookPlan {
    <#
    .SYNOPSIS
        Reads a plan file and shows its targets and approval state.
    .EXAMPLE
        Get-RunbookPlan -PlanPath .\plans\plan-<id>.json | Format-List
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$PlanPath)
    Get-Content -Path $PlanPath -Raw | ConvertFrom-Json
}
