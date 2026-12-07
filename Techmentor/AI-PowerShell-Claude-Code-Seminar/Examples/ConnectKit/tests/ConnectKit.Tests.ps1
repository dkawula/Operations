#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Ring 0: no tenant, no az, no Graph module needed. az is mocked at Invoke-AzCli; Graph cmdlets are stubbed then mocked.

BeforeAll {
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'ConnectKit\ConnectKit.psd1') -Force
    $script:cfgPath = Join-Path $root 'config\ConnectKit.psd1'

    function script:New-TestJwt([hashtable]$Claims) {
        $enc = { param($o) [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($o | ConvertTo-Json -Compress))).TrimEnd('=').Replace('+', '-').Replace('/', '_') }
        '{0}.{1}.sig' -f (& $enc @{ alg = 'none' }), (& $enc $Claims)
    }
    $script:mfaJwt = New-TestJwt @{ upn = 'dave@lab.example'; tid = '00000000-0000-0000-0000-000000000000'; amr = @('pwd', 'mfa'); exp = 1893456000 }
    $script:pwdJwt = New-TestJwt @{ upn = 'dave@lab.example'; tid = '00000000-0000-0000-0000-000000000000'; amr = @('pwd'); exp = 1893456000 }

    # Graph cmdlets may not be installed on the test box: stub them inside the module so they can be mocked.
    InModuleScope ConnectKit {
        if (-not (Get-Command Connect-MgGraph -CommandType Cmdlet -ErrorAction SilentlyContinue)) { function script:Connect-MgGraph { param($Scopes, $TenantId, $ContextScope, [switch]$NoWelcome, [switch]$UseDeviceCode) } }
        if (-not (Get-Command Get-MgContext -CommandType Cmdlet -ErrorAction SilentlyContinue)) { function script:Get-MgContext { } }
        if (-not (Get-Command Invoke-MgGraphRequest -CommandType Cmdlet -ErrorAction SilentlyContinue)) { function script:Invoke-MgGraphRequest { param($Method, $Uri, $OutputType) } }
    }
    $script:oldHome = $HOME
}

Describe 'Import-ConnectConfig' {
    It 'loads the sample config' {
        (Import-ConnectConfig -Path $cfgPath).ProfileName | Should -Be 'seminar-lab'
    }
    It 'refuses write scopes in the Read set' {
        $bad = Join-Path $TestDrive 'bad.psd1'
        (Get-Content $cfgPath -Raw) -replace "'Directory.Read.All'", "'Directory.ReadWrite.All'" | Set-Content $bad
        { Import-ConnectConfig -Path $bad } | Should -Throw '*read scopes*'
    }
}

Describe 'Use-IsolatedAzProfile' {
    It 'points AZURE_CONFIG_DIR at its own folder and can put it back' {
        $before = $env:AZURE_CONFIG_DIR
        $prev = Use-IsolatedAzProfile -Name 'pester-test' -InformationAction SilentlyContinue
        $env:AZURE_CONFIG_DIR | Should -BeLike '*.azprofiles*pester-test'
        Use-IsolatedAzProfile -Restore $prev
        $env:AZURE_CONFIG_DIR | Should -Be $before
    }
}

Describe 'Assert-SafeSubscription' {
    BeforeAll {
        $script:ctx = [pscustomobject]@{ User = 'dave@lab.example'; TenantId = 't1'; SubscriptionName = 'Training Lab Sub'; SubscriptionId = 's'; Profile = 'p' }
    }
    It 'refuses a deny-listed subscription even when typed right' {
        $c = $ctx.PSObject.Copy(); $c.SubscriptionName = 'Contoso-Production'
        { Assert-SafeSubscription -Context $c -TypedName 'Contoso-Production' -InformationAction SilentlyContinue } | Should -Throw '*deny pattern*'
    }
    It 'refuses the wrong tenant before asking anything' {
        { Assert-SafeSubscription -Context $ctx -ExpectedTenantId 't2' -TypedName 'Training Lab Sub' -InformationAction SilentlyContinue } | Should -Throw '*Wrong tenant*'
    }
    It 'is case-sensitive about the typed name' {
        { Assert-SafeSubscription -Context $ctx -TypedName 'training lab sub' -InformationAction SilentlyContinue } | Should -Throw '*does not match*'
    }
    It 'asks for the name when none is given' {
        Mock Read-ConfirmName { 'Training Lab Sub' } -ModuleName ConnectKit
        Assert-SafeSubscription -Context $ctx -InformationAction SilentlyContinue | Should -BeTrue
        Should -Invoke Read-ConfirmName -Times 1 -Exactly -ModuleName ConnectKit
    }
}

Describe 'Test-MfaToken' {
    It 'reads amr from the token and reports MFA' {
        $r = Test-MfaToken -Token $mfaJwt
        $r.IsMfa | Should -BeTrue
        $r.AuthMethods | Should -Be 'pwd,mfa'
        $r.User | Should -Be 'dave@lab.example'
    }
    It 'throws on a single-factor sign-in when -Require is used' {
        { Test-MfaToken -Token $pwdJwt -Require } | Should -Throw '*not multi-factor*'
    }
    It 'rejects something that is not a JWT' {
        { ConvertFrom-JwtPayload -Token 'not-a-token' } | Should -Throw '*Not a JWT*'
    }
}

Describe 'Connect-LabTenant' {
    BeforeEach {
        $env:CK_LOG = Join-Path $TestDrive 'logs'
        $cfg = Join-Path $TestDrive 'ck.psd1'
        (Get-Content $cfgPath -Raw) -replace "LogPath\s*=\s*'[^']*'", "LogPath = '$($env:CK_LOG -replace "'", "''")'" | Set-Content $cfg
        $script:testCfg = $cfg
        $script:saved = $env:AZURE_CONFIG_DIR
        Mock Invoke-AzCli -ModuleName ConnectKit -ParameterFilter { $Arguments[0] -eq 'login' } { $null }
        Mock Invoke-AzCli -ModuleName ConnectKit -ParameterFilter { $Arguments[0] -eq 'account' -and $Arguments[1] -eq 'show' } {
            [pscustomobject]@{ user = @{ name = 'dave@lab.example' }; tenantId = '00000000-0000-0000-0000-000000000000'; name = 'Training Lab Sub'; id = 's1' }
        }
    }
    AfterEach { Use-IsolatedAzProfile -Restore $saved }

    It 'signs in with device code, checks MFA and logs the sign-in without the token' {
        Mock Invoke-AzCli -ModuleName ConnectKit -ParameterFilter { $Arguments[1] -eq 'get-access-token' } { [pscustomobject]@{ accessToken = $mfaJwt } }
        $r = Connect-LabTenant -ConfigPath $testCfg -DeviceCode -TypedName 'Training Lab Sub' -InformationAction SilentlyContinue
        $r.AuthMethods | Should -Be 'pwd,mfa'
        Should -Invoke Invoke-AzCli -ModuleName ConnectKit -ParameterFilter { $Arguments -contains '--use-device-code' -and $Arguments -contains '--tenant' } -Times 1 -Exactly
        $log = Get-Content (Get-ChildItem $env:CK_LOG -Filter *.jsonl).FullName -Raw
        $log | Should -Match '"event":"signin"'
        $log | Should -Not -Match 'eyJ'          # no JWT ever lands in the log
    }
    It 'refuses a single-factor sign-in and puts the old az profile back' {
        Mock Invoke-AzCli -ModuleName ConnectKit -ParameterFilter { $Arguments[1] -eq 'get-access-token' } { [pscustomobject]@{ accessToken = $pwdJwt } }
        $env:AZURE_CONFIG_DIR = 'C:\before'
        { Connect-LabTenant -ConfigPath $testCfg -TypedName 'Training Lab Sub' -InformationAction SilentlyContinue } | Should -Throw '*not multi-factor*'
        $env:AZURE_CONFIG_DIR | Should -Be 'C:\before'
    }
}

Describe 'Connect-GraphScoped' {
    It 'asks only for the Read scopes, process-scoped, and warns about extra consent' {
        Mock Connect-MgGraph -ModuleName ConnectKit { }
        Mock Get-MgContext -ModuleName ConnectKit { [pscustomobject]@{ Account = 'dave@lab.example'; TenantId = 't'; Scopes = @('User.Read', 'Directory.Read.All', 'AuditLog.Read.All', 'Mail.Send') } }
        Mock Write-ConnectionLog -ModuleName ConnectKit { }
        $r = Connect-GraphScoped -ConfigPath $cfgPath -Access Read -WarningVariable w -WarningAction SilentlyContinue
        $r.ExtraScopes | Should -Be @('Mail.Send')
        "$w" | Should -BeLike '*Mail.Send*'
        Should -Invoke Connect-MgGraph -ModuleName ConnectKit -ParameterFilter { $ContextScope -eq 'Process' -and ($Scopes -join ',') -eq 'User.Read,Directory.Read.All,AuditLog.Read.All' } -Times 1 -Exactly
    }
}

Describe 'Invoke-LabApi' {
    BeforeEach {
        Mock Invoke-AzCli -ModuleName ConnectKit { [pscustomobject]@{ accessToken = 'abc.def.ghi' } }
        Mock Write-ConnectionLog -ModuleName ConnectKit { }
        Mock Start-Sleep -ModuleName ConnectKit { }
    }
    It 'refuses plain http' {
        { Invoke-LabApi -Uri 'http://example.com/x' } | Should -Throw '*https*'
    }
    It 'does not call the API for a DELETE under -WhatIf' {
        Mock Invoke-RestMethod -ModuleName ConnectKit { 'called' }
        Invoke-LabApi -Uri 'https://management.azure.com/subscriptions/s/resourceGroups/rg-seminar-lab/providers/Microsoft.Compute/virtualMachines/lab-srv01?api-version=2024-07-01' -Method DELETE -WhatIf
        Should -Invoke Invoke-RestMethod -ModuleName ConnectKit -Times 0
        Should -Invoke Invoke-AzCli -ModuleName ConnectKit -Times 0
    }
    It 'refuses an Azure write outside the lab resource group, and calls nothing' {
        Mock Invoke-RestMethod -ModuleName ConnectKit { 'called' }
        { Invoke-LabApi -Uri 'https://management.azure.com/subscriptions/s/resourceGroups/rg-payroll-prod?api-version=2021-04-01' -Method DELETE -Confirm:$false } | Should -Throw '*only allowed inside the lab resource group*'
        { Invoke-LabApi -Uri 'https://management.azure.com/subscriptions/s/resourceGroups/rg-seminar-lab-old?api-version=2021-04-01' -Method DELETE -Confirm:$false } | Should -Throw '*lab resource group*'
        { Invoke-LabApi -Uri 'https://management.azure.com/subscriptions/s/providers/Microsoft.Authorization/roleAssignments/x?api-version=2022-04-01' -Method PUT -Confirm:$false } | Should -Throw '*lab resource group*'
        Should -Invoke Invoke-RestMethod -ModuleName ConnectKit -Times 0
    }
    It 'allows an Azure write inside the lab resource group' {
        Mock Invoke-RestMethod -ModuleName ConnectKit { 'ok' }
        Invoke-LabApi -Uri 'https://management.azure.com/subscriptions/s/resourceGroups/RG-Seminar-Lab/providers/Microsoft.Compute/virtualMachines/lab-srv01/start?api-version=2024-07-01' -Method POST -Confirm:$false | Should -Be 'ok'
    }
    It 'retries a 429 and then succeeds' {
        $script:n = 0
        Mock Invoke-RestMethod -ModuleName ConnectKit {
            $script:n++
            if ($script:n -eq 1) {
                $resp = [System.Net.Http.HttpResponseMessage]::new([System.Net.HttpStatusCode]::TooManyRequests)
                throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('throttled', $resp)
            }
            [pscustomobject]@{ value = @(1, 2) }
        }
        (Invoke-LabApi -Uri 'https://management.azure.com/x').value.Count | Should -Be 2
        Should -Invoke Start-Sleep -ModuleName ConnectKit -Times 1 -Exactly
    }
}

Describe 'Get-SignInEvidence' {
    It 'marks which sign-ins satisfied MFA' {
        Mock Invoke-MgGraphRequest -ModuleName ConnectKit {
            [pscustomobject]@{ value = @(
                [pscustomobject]@{ createdDateTime = '2026-12-07T15:00:00Z'; appDisplayName = 'Azure CLI'; authenticationRequirement = 'multiFactorAuthentication'; status = @{ errorCode = 0 }; location = @{ city = 'Calgary'; countryOrRegion = 'CA' } },
                [pscustomobject]@{ createdDateTime = '2026-12-07T14:00:00Z'; appDisplayName = 'Graph PowerShell'; authenticationRequirement = 'singleFactorAuthentication'; status = @{ errorCode = 50126 }; location = @{ city = 'Calgary'; countryOrRegion = 'CA' } }) }
        }
        $r = Get-SignInEvidence -UserPrincipalName "o'brien@lab.example"
        $r[0].IsMfa | Should -BeTrue
        $r[1].Result | Should -Be 'Failed 50126'
        Should -Invoke Invoke-MgGraphRequest -ModuleName ConnectKit -ParameterFilter { $Uri -like "*o''brien*" } -Times 1
    }
}

Describe 'New-McpConfig' {
    It 'writes Learn over http and Azure read-only, with the Windows npx wrapper' {
        $p = Join-Path $TestDrive '.mcp.json'
        New-McpConfig -Path $p -IncludeAzure -WindowsNpx | Out-Null
        $j = Get-Content $p -Raw | ConvertFrom-Json
        $j.mcpServers.'microsoft-learn'.type | Should -Be 'http'
        $j.mcpServers.azure.command | Should -Be 'cmd'
        $j.mcpServers.azure.args | Should -Contain '--read-only'
        (Get-Content $p -Raw) | Should -Not -Match '(?i)secret|password|key"'
    }
}
