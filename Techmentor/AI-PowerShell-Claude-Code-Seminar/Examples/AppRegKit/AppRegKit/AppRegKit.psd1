@{
    RootModule        = 'AppRegKit.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '8c1b2a3d-4e5f-4a6b-9c7d-0e1f2a3b4c5d'
    Author            = 'Workshop reference solution'
    Description       = 'Entra app registrations as code: config-driven, idempotent, with a tenant gate and sign-in reporting.'
    PowerShellVersion = '7.2'
    RequiredModules   = @()
    FunctionsToExport = @(
        'Connect-AppRegKit'
        'New-AppRegistrationFromConfig'
        'New-AdminScriptsApp'
        'Get-AppSignInReport'
        'Remove-AppRegistrationSafely'
        'New-AppRegistrationSet'
        'Grant-AppAzureRole'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
