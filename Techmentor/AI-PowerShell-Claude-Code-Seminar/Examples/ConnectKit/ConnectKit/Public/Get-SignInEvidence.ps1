function Get-SignInEvidence {
    <#
    .SYNOPSIS
    Reads your recent Entra sign-ins and shows whether each one satisfied MFA. Needs AuditLog.Read.All (and Entra ID P1/P2 for sign-in logs).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$UserPrincipalName,
        [ValidateRange(1, 50)][int]$Top = 10
    )
    $upn = $UserPrincipalName.Replace("'", "''")
    $uri = "v1.0/auditLogs/signIns?`$filter=userPrincipalName eq '$upn'&`$top=$Top"
    $r = Invoke-MgGraphRequest -Method GET -Uri $uri -OutputType PSObject
    foreach ($s in $r.value) {
        [pscustomobject]@{
            Time        = $s.createdDateTime
            App         = $s.appDisplayName
            Requirement = $s.authenticationRequirement
            IsMfa       = $s.authenticationRequirement -eq 'multiFactorAuthentication'
            Result      = if ($s.status.errorCode -eq 0) { 'Success' } else { "Failed $($s.status.errorCode)" }
            Location    = "$($s.location.city), $($s.location.countryOrRegion)"
        }
    }
}
