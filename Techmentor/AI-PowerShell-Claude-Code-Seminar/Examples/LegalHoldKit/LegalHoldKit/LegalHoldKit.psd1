@{
    RootModule        = 'LegalHoldKit.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '5b1e7c3a-2d84-4f6e-9a0b-7c3d1e2f4a68'
    Author            = 'Seminar reference solution'
    Description       = 'Capstone A: put a mailbox on legal hold and check it for suspicious activity, safely. Plan, two-person approval, hold, read-only investigation, hashed evidence pack.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Connect-LegalHoldCase', 'New-LegalHoldPlan', 'Approve-LegalHoldPlan', 'Invoke-LegalHold',
                          'Get-MailboxRiskSignal', 'Export-EvidencePack', 'Import-LegalHoldConfig')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
