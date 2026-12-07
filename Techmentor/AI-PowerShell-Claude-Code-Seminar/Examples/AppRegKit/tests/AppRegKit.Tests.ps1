#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Ring 0: no tenant needed. Every Graph call is mocked.

BeforeAll {
    # Stub Graph cmdlets if the Graph modules aren't installed, so Pester can mock them.
    $stubs = 'Get-MgApplication', 'New-MgApplication', 'Update-MgApplication', 'Remove-MgApplication',
             'Get-MgServicePrincipal', 'New-MgServicePrincipal', 'Get-MgContext', 'Get-MgAuditLogSignIn',
             'Connect-MgGraph', 'Disconnect-MgGraph', 'Get-MgOrganization', 'New-SelfSignedCertificate'
    foreach ($name in $stubs) {
        if (-not (Get-Command $name -ErrorAction SilentlyContinue)) {
            # The stub declares the parameters the module uses, so -ParameterFilter can see them.
            New-Item -Path "function:global:$name" -Value {
                [CmdletBinding()]
                param($Filter, $ApplicationId, $AppId, $DisplayName, $SignInAudience, $RequiredResourceAccess,
                      $Web, $Spa, $PublicClient, $IsFallbackPublicClient, $KeyCredentials, $Property, $Top,
                      $Scopes, $TenantId, $ClientId, [switch]$UseDeviceCode, [switch]$NoWelcome,
                      $Subject, $CertStoreLocation, $KeyExportPolicy, $KeySpec, $KeyLength, $NotAfter)
            } | Out-Null
        }
    }
    Import-Module (Join-Path (Split-Path $PSScriptRoot -Parent) 'AppRegKit\AppRegKit.psd1') -Force

    $script:graphSp = [pscustomobject]@{
        Id = 'sp-graph'; AppId = '00000003-0000-0000-c000-000000000000'
        Oauth2PermissionScopes = @([pscustomobject]@{ Value = 'User.Read'; Id = 'scope-user-read' })
        AppRoles               = @([pscustomobject]@{ Value = 'User.Read.All'; Id = 'role-user-read-all' })
    }
}

Describe 'New-AppRegistrationFromConfig' {
    BeforeEach {
        Mock -ModuleName AppRegKit Get-MgServicePrincipal { $graphSp } -ParameterFilter { $Filter -like "*00000003-0000-0000-c000-000000000000*" }
        Mock -ModuleName AppRegKit Get-MgServicePrincipal { [pscustomobject]@{ Id = 'sp-new' } } -ParameterFilter { $Filter -notlike "*00000003*" }
        Mock -ModuleName AppRegKit Get-MgContext { [pscustomobject]@{ TenantId = 'tenant-1' } }
        Mock -ModuleName AppRegKit New-MgApplication { [pscustomobject]@{ Id = 'obj-1'; AppId = 'client-1' } }
        Mock -ModuleName AppRegKit Update-MgApplication { }
        Mock -ModuleName AppRegKit Get-MgApplication { [pscustomobject]@{ Id = 'obj-1'; AppId = 'client-1' } } -ParameterFilter { $ApplicationId }
        $script:web = @{ DisplayName = 'Workshop Web App'; SignInAudience = 'AzureADMyOrg'; WebRedirectUris = @('https://localhost:5001/signin-oidc'); DelegatedPermissions = @('User.Read') }
    }

    It 'creates the app when none exists' {
        Mock -ModuleName AppRegKit Get-MgApplication { $null } -ParameterFilter { $Filter }
        $r = New-AppRegistrationFromConfig -App $web -OutputPath $TestDrive
        $r.ClientId | Should -Be 'client-1'
        Should -Invoke -ModuleName AppRegKit New-MgApplication -Times 1 -Exactly
    }
    It 'updates instead of duplicating when the app exists (idempotent)' {
        Mock -ModuleName AppRegKit Get-MgApplication { [pscustomobject]@{ Id = 'obj-1'; AppId = 'client-1' } } -ParameterFilter { $Filter }
        New-AppRegistrationFromConfig -App $web -OutputPath $TestDrive | Out-Null
        Should -Invoke -ModuleName AppRegKit New-MgApplication -Times 0 -Exactly
        Should -Invoke -ModuleName AppRegKit Update-MgApplication -Times 1 -Exactly
    }
    It 'resolves permission names to IDs' {
        Mock -ModuleName AppRegKit Get-MgApplication { $null } -ParameterFilter { $Filter }
        New-AppRegistrationFromConfig -App $web -OutputPath $TestDrive | Out-Null
        Should -Invoke -ModuleName AppRegKit New-MgApplication -ParameterFilter {
            $RequiredResourceAccess[0].ResourceAccess[0].Id -eq 'scope-user-read' -and $RequiredResourceAccess[0].ResourceAccess[0].Type -eq 'Scope'
        }
    }
    It 'throws on an unknown permission name' {
        Mock -ModuleName AppRegKit Get-MgApplication { $null } -ParameterFilter { $Filter }
        $bad = $web.Clone(); $bad.DelegatedPermissions = @('Not.A.Permission')
        { New-AppRegistrationFromConfig -App $bad -OutputPath $TestDrive } | Should -Throw '*Unknown delegated*'
    }
    It 'changes nothing with -WhatIf' {
        Mock -ModuleName AppRegKit Get-MgApplication { $null } -ParameterFilter { $Filter }
        New-AppRegistrationFromConfig -App $web -OutputPath $TestDrive -WhatIf
        Should -Invoke -ModuleName AppRegKit New-MgApplication -Times 0 -Exactly
    }
    It 'writes the IDs to a JSON file for the app code to read' {
        Mock -ModuleName AppRegKit Get-MgApplication { $null } -ParameterFilter { $Filter }
        New-AppRegistrationFromConfig -App $web -OutputPath $TestDrive | Out-Null
        (Get-Content (Join-Path $TestDrive 'Workshop-Web-App.json') -Raw | ConvertFrom-Json).ClientId | Should -Be 'client-1'
    }
}

Describe 'Remove-AppRegistrationSafely' {
    BeforeEach {
        Mock -ModuleName AppRegKit Get-MgApplication { [pscustomobject]@{ Id = 'obj-1'; AppId = 'client-1'; DisplayName = 'Workshop Web App' } }
        Mock -ModuleName AppRegKit Remove-MgApplication { }
    }
    It 'refuses when the typed name is wrong' {
        Mock -ModuleName AppRegKit Read-Host { 'workshop web app' }
        { Remove-AppRegistrationSafely -DisplayName 'Workshop Web App' -Confirm:$false } | Should -Throw '*did not match*'
        Should -Invoke -ModuleName AppRegKit Remove-MgApplication -Times 0 -Exactly
    }
    It 'deletes when the typed name matches exactly' {
        Mock -ModuleName AppRegKit Read-Host { 'Workshop Web App' }
        Remove-AppRegistrationSafely -DisplayName 'Workshop Web App' -Confirm:$false
        Should -Invoke -ModuleName AppRegKit Remove-MgApplication -Times 1 -Exactly
    }
}

Describe 'Connect-AppRegKit' {
    BeforeEach {
        Mock -ModuleName AppRegKit Connect-MgGraph { }
        Mock -ModuleName AppRegKit Disconnect-MgGraph { }
        Mock -ModuleName AppRegKit Get-MgContext { [pscustomobject]@{ Account = 'me@lab.example'; Scopes = @('User.Read') } }
        Mock -ModuleName AppRegKit Write-Host { }
    }
    It 'disconnects on a blocked tenant name' {
        Mock -ModuleName AppRegKit Get-MgOrganization { [pscustomobject]@{ DisplayName = 'Contoso PROD'; Id = 't1' } }
        { Connect-AppRegKit -Scopes User.Read } | Should -Throw '*blocked*'
        Should -Invoke -ModuleName AppRegKit Disconnect-MgGraph -Times 1
    }
    It 'disconnects when the typed tenant name is wrong' {
        Mock -ModuleName AppRegKit Get-MgOrganization { [pscustomobject]@{ DisplayName = 'Workshop Lab'; Id = 't1' } }
        Mock -ModuleName AppRegKit Read-Host { 'Some Other Tenant' }
        { Connect-AppRegKit -Scopes User.Read } | Should -Throw '*did not match*'
    }
    It 'continues when the typed tenant name matches' {
        Mock -ModuleName AppRegKit Get-MgOrganization { [pscustomobject]@{ DisplayName = 'Workshop Lab'; Id = 't1' } }
        Mock -ModuleName AppRegKit Read-Host { 'Workshop Lab' }
        (Connect-AppRegKit -Scopes User.Read).TenantName | Should -Be 'Workshop Lab'
    }
}
