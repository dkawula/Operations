function Grant-AppAzureRole {
    <#
    .SYNOPSIS
    Gives an app's service principal an Azure role on ONE lab resource group, and nothing wider.
    .DESCRIPTION
    The Azure half of "no portal": the app your automation signs in as gets exactly the role it
    needs, scoped to the lab resource group. The fence:
      - scope is always a resource group, never a subscription or management group,
      - the resource group name must start rg- and contain 'lab',
      - only roles on the allow list (Reader, Contributor, Virtual Machine Contributor),
        never Owner or User Access Administrator, which could hand out more access,
      - deny-listed subscriptions (prod, customer) are refused,
      - -WhatIf shows the exact assignment and makes no change.
    .EXAMPLE
    Grant-AppAzureRole -ClientId $app.ClientId -ResourceGroup rg-seminar-lab -Role Contributor -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$ClientId,
        [Parameter(Mandatory)][string]$ResourceGroup,
        [ValidateSet('Reader', 'Contributor', 'Virtual Machine Contributor')][string]$Role = 'Reader',
        [string[]]$DenySubscriptions = @('*prod*', '*production*', '*customer*')
    )
    if ($ResourceGroup -notmatch '^rg-[a-z0-9-]+$' -or $ResourceGroup -notmatch 'lab') {
        throw "Resource group '$ResourceGroup' must start rg- and contain 'lab'. Azure roles are only granted on a lab resource group."
    }
    $ctx = Invoke-AzCli -Arguments @('account', 'show')
    foreach ($p in $DenySubscriptions) {
        if ($ctx.name -like $p -or $ctx.id -like $p) { throw "Subscription '$($ctx.name)' matches deny pattern '$p'. No role was granted." }
    }
    $scope = "/subscriptions/$($ctx.id)/resourceGroups/$ResourceGroup"
    if ($PSCmdlet.ShouldProcess("$ClientId on $scope", "Grant Azure role '$Role'")) {
        $null = Invoke-AzCli -Arguments @('role', 'assignment', 'create', '--assignee', $ClientId, '--role', $Role, '--scope', $scope)
    }
    [pscustomobject]@{ ClientId = $ClientId; Role = $Role; Scope = $scope; Subscription = $ctx.name }
}
