@{
    RootModule        = 'IntuneDeviceKit.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '1b7d6a3e-62a4-4f0d-8f35-9c1f0b2e44c1'
    Author            = 'Seminar reference solution'
    Description       = 'Modern replacement for IntuneDeviceManagement.ps1: Microsoft Graph PowerShell SDK, least-privilege scopes, -WhatIf, typed confirmation for wipe and retire. Reference solution for Lab 10.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Connect-IntuneKit', 'Get-UserManagedDevice', 'Get-StaleManagedDevice', 'Export-ManagedDeviceReport', 'Invoke-ManagedDeviceAction')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
