function Remove-AppRegistrationSafely {
    <#
    .SYNOPSIS
    Deletes an app registration only after you type its display name. (Recipe 7.)
    .EXAMPLE
    Remove-AppRegistrationSafely -DisplayName 'Workshop Web App' -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param([Parameter(Mandatory)][string]$DisplayName)

    $app = Get-MgApplication -Filter "displayName eq '$DisplayName'" -ErrorAction Stop
    if (-not $app) { Write-Warning "No app named '$DisplayName'."; return }
    if (@($app).Count -gt 1) { throw "More than one app is named '$DisplayName'. Remove by object ID by hand." }

    Write-Host ("About to delete app '{0}' (client ID {1}, object ID {2})." -f $app.DisplayName, $app.AppId, $app.Id) -ForegroundColor Yellow
    if (-not $PSCmdlet.ShouldProcess($DisplayName, 'Delete app registration')) { return }

    $typed = Read-Host 'Type the app display name to delete it'
    if ($typed -cne $app.DisplayName) { throw 'Name did not match. Nothing was deleted.' }

    Remove-MgApplication -ApplicationId $app.Id -ErrorAction Stop
    Write-Host "Deleted. It stays in Entra's deleted items for 30 days if you need it back." -ForegroundColor Green
}
