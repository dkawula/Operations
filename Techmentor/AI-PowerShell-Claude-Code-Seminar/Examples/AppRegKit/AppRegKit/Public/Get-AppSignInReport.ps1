function Get-AppSignInReport {
    <#
    .SYNOPSIS
    Who signed in through this app, when, from where, and was MFA required? (Back half of recipe 3.)
    .DESCRIPTION
    Reads the Entra sign-in logs for one app. Needs AuditLog.Read.All and an Entra ID P1/P2
    licence for sign-in log access through Graph.
    .EXAMPLE
    Connect-AppRegKit -Scopes AuditLog.Read.All
    Get-AppSignInReport -ClientId 00000000-0000-0000-0000-000000000000 -Days 7 | Format-Table
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][guid]$ClientId,
        [ValidateRange(1, 30)][int]$Days = 7,
        [ValidateRange(1, 1000)][int]$Top = 200
    )

    $since = (Get-Date).ToUniversalTime().AddDays(-$Days).ToString('yyyy-MM-ddTHH:mm:ssZ')
    $filter = "appId eq '$ClientId' and createdDateTime ge $since"

    Get-MgAuditLogSignIn -Filter $filter -Top $Top -ErrorAction Stop | ForEach-Object {
        [pscustomobject]@{
            When              = $_.CreatedDateTime
            User              = $_.UserPrincipalName
            Result            = if ($_.Status.ErrorCode -eq 0) { 'Success' } else { "Failed ($($_.Status.ErrorCode))" }
            MfaRequirement    = $_.AuthenticationRequirement
            ConditionalAccess = $_.ConditionalAccessStatus
            IPAddress         = $_.IPAddress
            Location          = ('{0}, {1}' -f $_.Location.City, $_.Location.CountryOrRegion)
        }
    }
}
