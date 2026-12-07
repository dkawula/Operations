function Get-CurrentForest {
    # Thin wrapper so tests can mock forest discovery on a machine that is not domain joined.
    [CmdletBinding()]
    param()
    [System.DirectoryServices.ActiveDirectory.Forest]::GetCurrentForest()
}
