function Use-IsolatedAzProfile {
    <#
    .SYNOPSIS
    Points az (and anything that uses the Azure CLI credential, such as the Azure MCP Server) at its own profile folder.
    .DESCRIPTION
    Sets $env:AZURE_CONFIG_DIR for this process to ~/.azprofiles/<Name>. Your everyday az login is untouched,
    and a lab sign-in can't leak into a customer session (or the other way round). Returns the previous value
    so you can put it back with -Restore.
    .EXAMPLE
    $old = Use-IsolatedAzProfile -Name seminar-lab ; claude ; Use-IsolatedAzProfile -Restore $old
    #>
    [CmdletBinding(DefaultParameterSetName = 'Use')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Use')][ValidatePattern('^[a-z0-9-]{3,40}$')][string]$Name,
        [Parameter(ParameterSetName = 'Restore')][AllowEmptyString()][AllowNull()][string]$Restore
    )
    if ($PSCmdlet.ParameterSetName -eq 'Restore') {
        if ([string]::IsNullOrEmpty($Restore)) { Remove-Item Env:AZURE_CONFIG_DIR -ErrorAction SilentlyContinue }
        else { $env:AZURE_CONFIG_DIR = $Restore }
        return
    }
    $previous = $env:AZURE_CONFIG_DIR
    $dir = Join-Path (Join-Path $HOME '.azprofiles') $Name
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $env:AZURE_CONFIG_DIR = $dir
    Write-Information "az profile: $dir" -InformationAction Continue
    $previous
}
