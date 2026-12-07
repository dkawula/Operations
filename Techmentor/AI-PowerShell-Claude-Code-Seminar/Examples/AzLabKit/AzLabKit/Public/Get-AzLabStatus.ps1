function Get-AzLabStatus {
    <#
    .SYNOPSIS
        What exists, its power state, its tags. Use it before and after every change.
    .EXAMPLE
        Get-AzLabStatus -ConfigPath .\config\AzLab.psd1
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)] [string]$ConfigPath)
    $cfg = Import-AzLabConfig -Path $ConfigPath
    $exists = Invoke-AzCli -Arguments @('group', 'exists', '--name', $cfg.ResourceGroup)
    if (-not $exists) {
        return [pscustomobject]@{ ResourceGroup = $cfg.ResourceGroup; Exists = $false; PowerState = $null; PublicIp = $null; Expires = $null }
    }
    $vm = Invoke-AzCli -Arguments @('vm', 'show', '--resource-group', $cfg.ResourceGroup, '--name', $cfg.VmName, '--show-details')
    [pscustomobject]@{
        ResourceGroup = $cfg.ResourceGroup
        Exists        = $true
        PowerState    = $vm.powerState
        PublicIp      = $vm.publicIps
        Expires       = $vm.tags.expires
    }
}
