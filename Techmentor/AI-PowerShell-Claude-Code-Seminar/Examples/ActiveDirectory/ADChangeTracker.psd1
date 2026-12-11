@{
    RootModule        = 'ADChangeTracker.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '6f2b8a1e-3c4d-4e7a-9b1f-2a7c5d9e8f10'
    Author            = 'AD Operations'
    Description       = 'Near-real-time Active Directory change tracking, Sites & Services topology map and replication health with interactive HTML reporting.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @(
        'Invoke-ADChangeCollection', 'New-ADChangeReport', 'Get-ADChangeHistory', 'Open-ADChangeReport',
        'Get-ADSiteTopology', 'Get-ADReplicationHealth', 'Test-ADAuditReadiness', 'Enable-ADChangeAuditing',
        'Install-ADChangeTracker', 'Uninstall-ADChangeTracker', 'Get-TrackerConfig'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
