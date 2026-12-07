function Import-ConnectConfig {
    <#
    .SYNOPSIS
    Loads and checks the ConnectKit config (tenant, deny list, Graph scopes).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $cfg = Import-PowerShellDataFile -Path $Path
    foreach ($k in 'TenantId', 'ProfileName', 'DenySubscriptions', 'GraphScopes', 'MfaMethods') {
        if (-not $cfg.ContainsKey($k)) { throw "Config '$Path' is missing '$k'." }
    }
    if ($cfg.ProfileName -notmatch '^[a-z0-9-]{3,40}$') { throw "ProfileName must be 3-40 lower-case letters, digits or dashes." }
    if ($cfg.GraphScopes.Read -match '\.ReadWrite\.|PrivilegedOperations') { throw "GraphScopes.Read must only hold read scopes." }
    $cfg
}
