#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Ring 0 unit tests: no Azure, no az CLI needed. Every az call is mocked at Invoke-AzCli.

BeforeAll {
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'AzLabKit\AzLabKit.psd1') -Force
    $script:cfgPath = Join-Path $root 'config\AzLab.psd1'
    $script:pw = ConvertTo-SecureString 'Workshop-Only-123!' -AsPlainText -Force
    $script:labCtx = [pscustomobject]@{ name = 'Training Lab Sub'; id = '00000000-0000-0000-0000-000000000001'; tenantId = 't'; user = @{ name = 'dave@lab.example' } }
}

Describe 'Import-AzLabConfig' {
    It 'loads the sample config' {
        (Import-AzLabConfig -Path $cfgPath).ResourceGroup | Should -Be 'rg-seminar-lab'
    }
    It 'insists on an rg- prefix so labs are easy to find' {
        $bad = Join-Path $TestDrive 'bad.psd1'
        (Get-Content $cfgPath -Raw) -replace 'rg-seminar-lab', 'MyStuff' | Set-Content $bad
        { Import-AzLabConfig -Path $bad } | Should -Throw '*rg-something*'
    }
    It 'insists the lab group name says lab' {
        $bad = Join-Path $TestDrive 'nolab.psd1'
        (Get-Content $cfgPath -Raw) -replace 'rg-seminar-lab', 'rg-payroll' | Set-Content $bad
        { Import-AzLabConfig -Path $bad } | Should -Throw "*contain 'lab'*"
    }
    It 'refuses a public address range for the lab VNet' {
        $bad = Join-Path $TestDrive 'pub.psd1'
        (Get-Content $cfgPath -Raw) -replace '10\.250\.0\.0/16', '20.1.0.0/16' | Set-Content $bad
        { Import-AzLabConfig -Path $bad } | Should -Throw '*private range*'
    }
}

Describe 'Assert-AzLabTarget' {
    It 'refuses a deny-listed subscription even with the right typed name' {
        $ctx = [pscustomobject]@{ SubscriptionName = 'Contoso-Production'; SubscriptionId = 'x'; User = 'u' }
        { Assert-AzLabTarget -Context $ctx -DenyList '*prod*' -TypedName 'Contoso-Production' -InformationAction SilentlyContinue } | Should -Throw '*deny pattern*'
    }
    It 'refuses when the typed name does not match' {
        $ctx = [pscustomobject]@{ SubscriptionName = 'Training Lab Sub'; SubscriptionId = 'x'; User = 'u' }
        { Assert-AzLabTarget -Context $ctx -DenyList '*prod*' -TypedName 'training lab sub' -InformationAction SilentlyContinue } | Should -Throw '*does not match*'
    }
    It 'passes for a lab subscription typed exactly' {
        $ctx = [pscustomobject]@{ SubscriptionName = 'Training Lab Sub'; SubscriptionId = 'x'; User = 'u' }
        Assert-AzLabTarget -Context $ctx -DenyList '*prod*' -TypedName 'Training Lab Sub' -InformationAction SilentlyContinue | Should -BeTrue
    }
}

Describe 'New-AzLab' {
    BeforeEach {
        $script:calls = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName AzLabKit Get-MyPublicIp { '203.0.113.10' }
        Mock -ModuleName AzLabKit Invoke-AzCli {
            $script:calls.Add($Arguments -join ' ')
            if ($Arguments[0] -eq 'account') { return $script:labCtx }
            if ($Arguments[0] -eq 'group' -and $Arguments[1] -eq 'exists') { return $false }
        }
    }
    It 'creates nothing with -WhatIf (only reads the context)' {
        New-AzLab -ConfigPath $cfgPath -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -WhatIf -InformationAction SilentlyContinue | Out-Null
        ($calls | Where-Object { $_ -match ' create|auto-shutdown' }) | Should -BeNullOrEmpty
    }
    It 'tags the resource group with owner, purpose and expiry' {
        New-AzLab -ConfigPath $cfgPath -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -InformationAction SilentlyContinue | Out-Null
        $g = $calls | Where-Object { $_ -like 'group create*' }
        $g | Should -Match 'owner=your-name'
        $g | Should -Match 'purpose=training'
        $g | Should -Match 'expires=\d{4}-\d{2}-\d{2}'
    }
    It 'opens RDP to the caller IP only, never to the internet' {
        New-AzLab -ConfigPath $cfgPath -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -InformationAction SilentlyContinue | Out-Null
        $rule = $calls | Where-Object { $_ -like 'network nsg rule create*' }
        $rule | Should -Match '203\.0\.113\.10/32'
        $rule | Should -Not -Match '\*|0\.0\.0\.0/0|Internet'
    }
    It 'creates the VM with no default NSG rule and sets auto-shutdown' {
        New-AzLab -ConfigPath $cfgPath -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -InformationAction SilentlyContinue | Out-Null
        ($calls | Where-Object { $_ -like 'vm create*' }) | Should -Match '--nsg-rule NONE'
        ($calls | Where-Object { $_ -like 'vm auto-shutdown*' }) | Should -Match '--time 0300'
    }
    It 'builds its own private VNet in the lab group and puts the VM in it' {
        New-AzLab -ConfigPath $cfgPath -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -InformationAction SilentlyContinue | Out-Null
        $v = $calls | Where-Object { $_ -like 'network vnet create*' }
        $v | Should -Match '--resource-group rg-seminar-lab --name vnet-seminar-lab --address-prefixes 10\.250\.0\.0/16'
        ($calls | Where-Object { $_ -like 'vm create*' }) | Should -Match '--vnet-name vnet-seminar-lab --subnet snet-lab'
        ($calls | Where-Object { $_ -match 'peering' }) | Should -BeNullOrEmpty
    }
    It 'scopes every write to the lab resource group' {
        New-AzLab -ConfigPath $cfgPath -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -InformationAction SilentlyContinue | Out-Null
        $writes = $calls | Where-Object { $_ -match ' create| auto-shutdown' }
        $writes.Count | Should -BeGreaterThan 3
        foreach ($w in $writes) { $w | Should -Match '(--resource-group|--name) rg-seminar-lab( |$)' }
    }
    It 'refuses to build into an existing group it did not create' {
        Mock -ModuleName AzLabKit Invoke-AzCli {
            $script:calls.Add($Arguments -join ' ')
            if ($Arguments[0] -eq 'account') { return $script:labCtx }
            if ($Arguments[1] -eq 'exists') { return $true }
            if ($Arguments[1] -eq 'show') { return [pscustomobject]@{ name = 'rg-seminar-lab'; tags = [pscustomobject]@{ app = 'payroll' } } }
        }
        { New-AzLab -ConfigPath $cfgPath -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -InformationAction SilentlyContinue } | Should -Throw '*not created by AzLabKit*'
        ($calls | Where-Object { $_ -match 'create' }) | Should -BeNullOrEmpty
    }
    It 'builds nothing when the subscription is deny-listed' {
        Mock -ModuleName AzLabKit Invoke-AzCli {
            $script:calls.Add($Arguments -join ' ')
            if ($Arguments[0] -eq 'account') { return [pscustomobject]@{ name = 'Customer-PROD'; id = 'p'; tenantId = 't'; user = @{ name = 'x' } } }
        }
        { New-AzLab -ConfigPath $cfgPath -AdminPassword $pw -TypedSubscriptionName 'Customer-PROD' -InformationAction SilentlyContinue } | Should -Throw
        ($calls | Where-Object { $_ -match 'create' }) | Should -BeNullOrEmpty
    }
}

Describe 'Invoke-AzLabGuestScript' {
    It 'passes the script as @file, never inline' {
        $script:calls = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName AzLabKit Invoke-AzCli {
            $script:calls.Add($Arguments -join ' ')
            [pscustomobject]@{ value = @([pscustomobject]@{ code = 'ComponentStatus/StdOut/succeeded'; message = 'ok' }, [pscustomobject]@{ code = 'ComponentStatus/StdErr/succeeded'; message = '' }) }
        }
        $guest = Join-Path (Split-Path $PSScriptRoot -Parent) 'guest\Configure-Guest.ps1'
        $r = Invoke-AzLabGuestScript -ConfigPath $cfgPath -ScriptPath $guest -Confirm:$false
        $r.Succeeded | Should -BeTrue
        $calls[0] | Should -Match '--scripts @.*Configure-Guest\.ps1$'
    }
}

Describe 'Remove-AzLab' {
    BeforeEach {
        $script:calls = [System.Collections.Generic.List[string]]::new()
        $script:rgTags = [pscustomobject]@{ createdBy = 'AzLabKit'; purpose = 'training' }
        $script:locks = @()
        $script:vnets = @([pscustomobject]@{ name = 'vnet-seminar-lab'; virtualNetworkPeerings = @() })
        Mock -ModuleName AzLabKit Invoke-AzCli {
            $script:calls.Add($Arguments -join ' ')
            switch -Regex ($Arguments -join ' ') {
                '^account'            { return $script:labCtx }
                '^group exists'       { return $true }
                '^group show'         { return [pscustomobject]@{ name = 'rg-seminar-lab'; tags = $script:rgTags } }
                '^lock list'          { return $script:locks }
                '^network vnet list'  { return $script:vnets }
                '^resource list'      { return @([pscustomobject]@{ name = 'lab-srv01' }) }
            }
        }
    }
    It 'deletes nothing when the typed name is wrong' {
        { Remove-AzLab -ConfigPath $cfgPath -TypedResourceGroup 'rg-other' -Confirm:$false -InformationAction SilentlyContinue } | Should -Throw '*does not match*'
        ($calls | Where-Object { $_ -like 'group delete*' }) | Should -BeNullOrEmpty
    }
    It 'deletes the lab group, and only that group, when every gate passes' {
        Remove-AzLab -ConfigPath $cfgPath -TypedResourceGroup 'rg-seminar-lab' -Confirm:$false -InformationAction SilentlyContinue
        $d = @($calls | Where-Object { $_ -match 'delete' })
        $d.Count | Should -Be 1
        $d[0] | Should -Match '^group delete --name rg-seminar-lab --yes'
    }
    It 'refuses to delete a group the kit did not create' {
        $script:rgTags = [pscustomobject]@{ app = 'payroll' }
        { Remove-AzLab -ConfigPath $cfgPath -TypedResourceGroup 'rg-seminar-lab' -Confirm:$false -InformationAction SilentlyContinue } | Should -Throw '*not created by AzLabKit*'
        ($calls | Where-Object { $_ -match 'delete' }) | Should -BeNullOrEmpty
    }
    It 'refuses to delete a group that has a lock' {
        $script:locks = @([pscustomobject]@{ name = 'keep-me'; level = 'CanNotDelete' })
        { Remove-AzLab -ConfigPath $cfgPath -TypedResourceGroup 'rg-seminar-lab' -Confirm:$false -InformationAction SilentlyContinue } | Should -Throw '*lock*'
        ($calls | Where-Object { $_ -match 'delete' }) | Should -BeNullOrEmpty
    }
    It 'refuses to delete when the lab VNet is peered to another network' {
        $script:vnets = @([pscustomobject]@{ name = 'vnet-seminar-lab'; virtualNetworkPeerings = @([pscustomobject]@{ name = 'to-hub' }) })
        { Remove-AzLab -ConfigPath $cfgPath -TypedResourceGroup 'rg-seminar-lab' -Confirm:$false -InformationAction SilentlyContinue } | Should -Throw '*peered*'
        ($calls | Where-Object { $_ -match 'delete' }) | Should -BeNullOrEmpty
    }
}

Describe 'Invoke-AzCli' {
    It 'turns a non-zero exit code into an error' {
        InModuleScope AzLabKit {
            function az { $global:LASTEXITCODE = 1; 'ERROR: something broke' }
            { Invoke-AzCli -Arguments @('group', 'list') } | Should -Throw '*exit 1*'
        }
    }
}
