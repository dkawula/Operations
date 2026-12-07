@{
    RootModule        = 'ADHealthReport.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '6f0c1c4e-3d55-4c39-9a51-1d2f3e9b7a10'
    Author            = 'Seminar reference solution'
    Description       = 'Modernized weekly Active Directory health report. Reference solution for Labs 5 and 6 of the AI-Powered PowerShell seminar.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Import-HealthConfig', 'Get-DomainControllerList', 'Test-DCReachable', 'Get-DCServiceState', 'Get-DCHealth', 'ConvertTo-HealthReportHtml', 'Send-HealthReport', 'Invoke-ADHealthReport')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
