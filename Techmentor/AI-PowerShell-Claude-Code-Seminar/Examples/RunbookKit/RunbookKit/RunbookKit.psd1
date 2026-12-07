@{
    RootModule        = 'RunbookKit.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = 'c3a9e0d2-7f4b-4b8e-a1d6-2e5f9b0c7d31'
    Author            = 'Seminar reference solution'
    Description       = 'Plan, approve, apply, undo: approval-gated runbooks with guardrails. Reference solution for Lab 8.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @('New-RunbookPlan', 'Approve-RunbookPlan', 'Invoke-RunbookPlan', 'Undo-RunbookRun', 'Get-RunbookPlan')
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
