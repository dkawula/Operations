# Every value that BigDemo_V7.ps1 hardcoded, in one place. Edit this, not the code.
@{
    Lab = @{
        WorkingDir   = 'C:\DemoLab'          # no trailing backslash
        Organization = 'Workshop Lab'
        Owner        = 'Lab Admin'
        TimeZone     = 'UTC'
        VMPrefix     = 'LAB-'                # Restart-LabVM refuses VMs without this prefix
    }
    Domain = @{
        Name = 'lab.local'
    }
    Network = @{
        SwitchName = 'LabSwitch'
        Subnet     = '172.16.200.'           # /24, host number appended per VM
    }
    VMs = @(
        @{ Name = 'LAB-DC1';   IPNumber = 1;   Role = 'DomainController' }
        @{ Name = 'LAB-MGMT1'; IPNumber = 10;  Role = 'Management' }
    )
}
