@{
    RootModule        = 'ConnectKit.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '6d1f3c0e-6a7b-4d8f-9a51-2c3e4b5a6d70'
    Author            = 'Seminar kit'
    Description       = 'Sign in to an Azure / Entra tenant the safe way: isolated az profile, device-code MFA, context banner, typed subscription gate, MFA proof from the token, scoped Graph, logged API calls.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @(
        'Import-ConnectConfig', 'Use-IsolatedAzProfile', 'Get-AzContextSummary', 'Assert-SafeSubscription',
        'Connect-LabTenant', 'ConvertFrom-JwtPayload', 'Test-MfaToken', 'Connect-GraphScoped',
        'Invoke-LabApi', 'Get-SignInEvidence', 'New-McpConfig'
    )
}
