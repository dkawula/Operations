@{
    RootModule        = 'DemoLabKit.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '5d3f6c1e-8a2b-4c7d-9e0f-1a2b3c4d5e6f'
    Author            = 'Workshop reference solution'
    Description       = 'Helpers extracted from the BigDemo lab scripts (dkawula/Hyper-V), modernized with Claude Code.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @(
        'Import-LabConfig'
        'Write-LabLog'
        'Confirm-LabPath'
        'New-LabUnattendFile'
        'Wait-LabVMReady'
        'Restart-LabVM'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
    PrivateData       = @{ PSData = @{ Tags = @('Hyper-V', 'Lab', 'Workshop') } }
}
