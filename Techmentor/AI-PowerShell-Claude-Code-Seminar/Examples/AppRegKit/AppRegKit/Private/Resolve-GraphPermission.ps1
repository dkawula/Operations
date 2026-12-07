function Resolve-GraphPermission {
    <#
    .SYNOPSIS
    Turns friendly permission names ('User.Read', 'Sites.Selected') into the GUIDs Entra needs.
    .DESCRIPTION
    Looks the names up on the Microsoft Graph service principal in YOUR tenant instead of
    hardcoding GUIDs, so the config file stays readable. Delegated = Scope, application = Role.
    #>
    [CmdletBinding()]
    param(
        [string[]]$Delegated = @(),
        [string[]]$Application = @()
    )
    $graphAppId = '00000003-0000-0000-c000-000000000000'   # Microsoft Graph, same in every tenant
    $graphSp = Get-MgServicePrincipal -Filter "appId eq '$graphAppId'" -Property Id, AppId, Oauth2PermissionScopes, AppRoles -ErrorAction Stop

    # @() matters: with one permission, foreach returns a single hashtable, and
    # hashtable += array throws "A hash table can only be added to another hash table".
    # Pester caught this one; see the M11 crash-test story.
    $access = @(foreach ($name in $Delegated) {
        $scope = $graphSp.Oauth2PermissionScopes | Where-Object Value -EQ $name
        if (-not $scope) { throw "Unknown delegated Graph permission '$name'." }
        @{ Id = $scope.Id; Type = 'Scope' }
    })
    $access += @(foreach ($name in $Application) {
        $role = $graphSp.AppRoles | Where-Object Value -EQ $name
        if (-not $role) { throw "Unknown application Graph permission '$name'." }
        @{ Id = $role.Id; Type = 'Role' }
    })

    if ($access.Count -eq 0) { return @() }
    , @(@{ ResourceAppId = $graphAppId; ResourceAccess = @($access) })
}
