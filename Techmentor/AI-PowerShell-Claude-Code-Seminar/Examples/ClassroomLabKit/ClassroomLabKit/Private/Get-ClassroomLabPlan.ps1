function Get-ClassroomLabPlan {
    # Every name and address for one lab, worked out in ONE place. Pure: no az calls, easy to test.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [hashtable]$Config,
        [Parameter(Mandatory)] [hashtable]$Lab
    )
    $n = [int]($Lab.Name -replace '\D')
    $o = 100 + $n
    [pscustomobject]@{
        Name          = $Lab.Name
        Student       = $Lab.Student
        StudentIp     = $Lab.StudentIp
        ResourceGroup = "rg-$($Config.Prefix)-$($Lab.Name)"
        VnetName      = "vnet-$($Lab.Name)"
        VnetPrefix    = "10.$o.0.0/16"
        SubnetName    = 'snet-lab'
        SubnetPrefix  = "10.$o.1.0/24"
        NsgName       = "nsg-$($Lab.Name)"
        DcName        = "$($Lab.Name)-dc"
        DcIp          = "10.$o.1.10"
        JumpName      = "$($Lab.Name)-jump"
        JumpIp        = "10.$o.1.20"
        JumpPipName   = "pip-$($Lab.Name)-jump"
        Tags          = @("owner=$($Config.Owner)", 'purpose=training', 'createdBy=ClassroomLabKit', "lab=$($Lab.Name)", "student=$($Lab.Student -replace '[^\w-]', '-')")
    }
}
