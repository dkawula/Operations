function Get-DomainControllerList {
    <#
    .SYNOPSIS
        Returns the DC names to check: from config if listed, else every DC in the current forest.
    .EXAMPLE
        Get-DomainControllerList -Configured @('DC01','DC02')
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [string[]]$Configured
    )
    if ($Configured -and $Configured.Count -gt 0) {
        Write-Verbose "Using $($Configured.Count) DC(s) from config."
        return $Configured
    }
    Write-Verbose 'Discovering domain controllers in the current forest.'
    $forest = Get-CurrentForest
    [string[]]($forest.Domains | ForEach-Object { $_.DomainControllers } | ForEach-Object { $_.Name })
}
