@{
    RootModule        = 'AzLabKit.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '9e4b2f71-0c8a-4d3e-b6a5-7f1d2c3e4a55'
    Author            = 'Seminar reference solution'
    Description       = 'Throwaway Azure lab with safety rails, driven by az CLI and az vm run-command. Builds only inside its own resource group and VNet. Reference solution for Lab 11.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Import-AzLabConfig', 'Get-AzLabContext', 'Assert-AzLabTarget', 'New-AzLab', 'Invoke-AzLabGuestScript', 'Get-AzLabStatus', 'Remove-AzLab')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
