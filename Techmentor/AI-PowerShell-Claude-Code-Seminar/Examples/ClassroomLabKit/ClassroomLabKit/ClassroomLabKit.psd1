@{
    RootModule        = 'ClassroomLabKit.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '4f6d1c2a-8b3e-4a71-9c55-2e7a0b9d3c18'
    Author            = 'Seminar instructor'
    Description       = 'Builds isolated classroom labs in Azure: per lab its own resource group and VNet, a Windows Server 2025 DC (claude.lab) and a domain-joined Windows 11 jumpbox with Claude Code. RDP only from the instructor and that student.'
    PowerShellVersion = '7.2'
    FunctionsToExport = @('Import-ClassroomLabConfig', 'Get-ClassroomLabContext', 'Assert-ClassroomLabTarget', 'New-ClassroomLab',
        'Add-ClassroomLabAccess', 'Set-ClassroomLabInstructorIp', 'Get-ClassroomLabStatus', 'Remove-ClassroomLab')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
