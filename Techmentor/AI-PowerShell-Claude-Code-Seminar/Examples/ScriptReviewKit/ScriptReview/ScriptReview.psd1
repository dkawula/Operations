@{
    RootModule        = 'ScriptReview.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '5d0c7c3e-6a51-4f2b-9b0e-3c1e2a9f7b11'
    Author            = 'Seminar Lab 1'
    Description       = 'A PowerShell script analyzer built with Claude Code: find, report, fix into a copy, compare side by side, audit-log every step.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('Invoke-ScriptReview', 'Export-ScriptReviewReport', 'Repair-ScriptReviewFinding', 'Compare-ScriptVersion',
                          'Set-ScriptReviewAudit', 'Write-ScriptReviewAudit', 'Test-ScriptReviewAuditLog', 'Get-ScriptReviewRule')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
