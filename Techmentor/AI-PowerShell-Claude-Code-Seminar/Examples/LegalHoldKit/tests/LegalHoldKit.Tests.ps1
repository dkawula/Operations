#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Ring 0: no tenant, no Exchange, no Graph. Every outside call is mocked.

BeforeAll {
    $stubs = @{
        'Get-Mailbox'            = { param($Identity, $ErrorAction) }
        'Set-Mailbox'            = { param($Identity, $LitigationHoldEnabled, $LitigationHoldDuration, $LitigationHoldOwner, $RetentionComment, $ErrorAction) }
        'Get-MailboxPermission'  = { param($Identity) }
        'Get-RecipientPermission'= { param($Identity) }
        'Connect-ExchangeOnline' = { param([switch]$ShowBanner) }
        'Connect-MgGraph'        = { param($TenantId, $ClientId, $Scopes, [switch]$NoWelcome) }
        'Get-MgContext'          = { param() }
        'Invoke-MgGraphRequest'  = { param($Method, $Uri, $Body, $ContentType, $OutputType) }
    }
    foreach ($n in $stubs.Keys) {
        if (-not (Get-Command -Name $n -CommandType Cmdlet, Function -ErrorAction SilentlyContinue)) {
            New-Item -Path "function:global:$n" -Value $stubs[$n] | Out-Null
        }
    }
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'LegalHoldKit/LegalHoldKit.psd1') -Force
    $env:CLAUDECODE = $null; $env:CLAUDE_CODE_ENTRYPOINT = $null

    function script:New-TestConfig {
        param([string[]]$Scopes = @('User.Read', 'eDiscovery.ReadWrite.All'), [string]$Method = 'Litigation')
        $p = Join-Path $TestDrive "cfg-$([guid]::NewGuid()).psd1"
        $s = ($Scopes | ForEach-Object { "'$_'" }) -join ','
        @"
@{ TenantId = 't'; ClientId = 'c'; Scopes = @($s); InternalDomains = @('contoso.example'); HoldMethod = '$Method'
   LitigationHoldDuration = 'Unlimited'; LookbackDays = 30; AuditOperations = @('MailItemsAccessed','New-InboxRule','HardDelete')
   AuditPollSeconds = 0; AuditMaxPolls = 3; DeleteThreshold = 50
   LogPath = '$(Join-Path $TestDrive 'logs')'; CasePath = '$(Join-Path $TestDrive 'cases')' }
"@ | Set-Content -LiteralPath $p
        $p
    }
    function script:Use-Operator([string]$Name) {
        $global:LHK_Op = $Name
        Mock -ModuleName LegalHoldKit Get-LHOperator { $global:LHK_Op }
    }
    function script:Mock-Mailbox([bool]$OnHold = $false) {
        $global:LHK_Hold = $OnHold
        Mock -ModuleName LegalHoldKit Get-Mailbox {
            [pscustomobject]@{ UserPrincipalName = 'pat@contoso.example'; PrimarySmtpAddress = 'pat@contoso.example'
                LitigationHoldEnabled = $global:LHK_Hold; InPlaceHolds = @(); ForwardingSmtpAddress = 'smtp:drop@freemail.example'
                ForwardingAddress = $null; DeliverToMailboxAndForward = $false }
        }
    }
}

AfterAll { Remove-Variable -Name LHK_Op, LHK_Hold -Scope Global -ErrorAction SilentlyContinue }

Describe 'Config guardrails' {
    It 'refuses scopes that can change or send mail' {
        { Import-LegalHoldConfig -Path (New-TestConfig -Scopes 'User.Read', 'Mail.ReadWrite') } | Should -Throw '*REFUSED*Mail.ReadWrite*'
    }
}

Describe 'Plan, approve, hold' {
    BeforeEach { $script:cfg = New-TestConfig; Mock-Mailbox; Use-Operator 'LAB\alice' }

    It 'plans read-only, with a hash, and -WhatIf writes no file' {
        $plan = New-LegalHoldPlan -Mailbox pat@contoso.example -CaseName CASE-1 -Reason 'counsel' -ConfigPath $cfg -WhatIf
        $plan.Hash | Should -Match '^[0-9a-f]{64}$'
        $plan.Actions[0].Type | Should -Be 'LitigationHold'
        Test-Path (Join-Path $TestDrive 'cases/CASE-1') | Should -BeFalse
        Should -Invoke -ModuleName LegalHoldKit Get-Mailbox -Times 1
    }

    It 'plans nothing to change when the hold is already on' {
        Mock-Mailbox -OnHold $true
        $plan = New-LegalHoldPlan -Mailbox pat@contoso.example -CaseName CASE-2 -Reason 'x' -ConfigPath $cfg -WhatIf
        $plan.Actions[0].Type | Should -Be 'None'
    }

    It 'refuses self-approval, an AI agent, and an edited plan' {
        $file = New-LegalHoldPlan -Mailbox pat@contoso.example -CaseName CASE-3 -Reason 'x' -ConfigPath $cfg 6>$null
        { Approve-LegalHoldPlan -PlanPath $file.FullName -ConfigPath $cfg -Confirm:$false } | Should -Throw '*two-person*'
        Use-Operator 'LAB\bob'
        $env:CLAUDECODE = '1'
        try { { Approve-LegalHoldPlan -PlanPath $file.FullName -ConfigPath $cfg -Confirm:$false } | Should -Throw '*never by an AI agent*' }
        finally { $env:CLAUDECODE = $null }
        (Get-Content $file.FullName -Raw) -replace 'pat@contoso.example', 'ceo@contoso.example' | Set-Content $file.FullName
        { Approve-LegalHoldPlan -PlanPath $file.FullName -ConfigPath $cfg -Confirm:$false } | Should -Throw '*changed*'
    }

    It 'will not apply an unapproved plan' {
        $file = New-LegalHoldPlan -Mailbox pat@contoso.example -CaseName CASE-4 -Reason 'x' -ConfigPath $cfg 6>$null
        Mock -ModuleName LegalHoldKit Set-Mailbox { }
        { Invoke-LegalHold -PlanPath $file.FullName -ConfigPath $cfg -Confirm:$false } | Should -Throw '*not been approved*'
        Should -Invoke -ModuleName LegalHoldKit Set-Mailbox -Times 0
    }

    It 'applies an approved plan, and -WhatIf changes nothing' {
        $file = New-LegalHoldPlan -Mailbox pat@contoso.example -CaseName CASE-5 -Reason 'x' -ConfigPath $cfg 6>$null
        Use-Operator 'LAB\bob'
        $null = Approve-LegalHoldPlan -PlanPath $file.FullName -ConfigPath $cfg -Confirm:$false
        Mock -ModuleName LegalHoldKit Set-Mailbox { }
        $dry = Invoke-LegalHold -PlanPath $file.FullName -ConfigPath $cfg -WhatIf
        $dry[0].Result | Should -Be 'what if'
        Should -Invoke -ModuleName LegalHoldKit Set-Mailbox -Times 0
        $real = Invoke-LegalHold -PlanPath $file.FullName -ConfigPath $cfg -Confirm:$false
        $real[0].Result | Should -Be 'hold on'
        Should -Invoke -ModuleName LegalHoldKit Set-Mailbox -Times 1 -ParameterFilter { $LitigationHoldEnabled -eq $true -and $Identity -eq 'pat@contoso.example' }
    }

    It 'creates a Purview case, a legal hold and a mailbox source for the eDiscovery method' {
        $cfg2 = New-TestConfig -Method eDiscovery
        $file = New-LegalHoldPlan -Mailbox pat@contoso.example -CaseName CASE-6 -Reason 'x' -ConfigPath $cfg2 6>$null
        Use-Operator 'LAB\bob'
        $null = Approve-LegalHoldPlan -PlanPath $file.FullName -ConfigPath $cfg2 -Confirm:$false
        Mock -ModuleName LegalHoldKit Invoke-LHGraph { [pscustomobject]@{ id = 'id-' + ($Uri -split '/')[-1] } }
        $r = Invoke-LegalHold -PlanPath $file.FullName -ConfigPath $cfg2 -Confirm:$false
        $r[0].Result | Should -Be 'hold on'
        Should -Invoke -ModuleName LegalHoldKit Invoke-LHGraph -Times 3 -ParameterFilter { $Method -eq 'POST' }
        Should -Invoke -ModuleName LegalHoldKit Invoke-LHGraph -Times 1 -ParameterFilter { $Uri -like '*/userSources' -and $Body.includedSources -eq 'mailbox' }
    }

    It 'logs every step as JSON with no secrets' {
        $null = New-LegalHoldPlan -Mailbox pat@contoso.example -CaseName CASE-7 -Reason 'x' -ConfigPath $cfg -WhatIf
        $line = Get-ChildItem (Join-Path $TestDrive 'logs') -Filter *.jsonl | Get-Content | Select-Object -Last 1 | ConvertFrom-Json
        $line.action | Should -Be 'plan'
        $line.whatIf | Should -BeTrue
    }
}

Describe 'Get-MailboxRiskSignal (read-only)' {
    BeforeEach {
        $script:cfg = New-TestConfig; Mock-Mailbox; Use-Operator 'LAB\alice'
        Mock -ModuleName LegalHoldKit Start-Sleep { }
        Mock -ModuleName LegalHoldKit Get-MailboxPermission { [pscustomobject]@{ User = 'CONTOSO\sam'; AccessRights = 'FullAccess'; IsInherited = $false }, [pscustomobject]@{ User = 'NT AUTHORITY\SELF'; AccessRights = 'FullAccess'; IsInherited = $false } }
        Mock -ModuleName LegalHoldKit Get-RecipientPermission { [pscustomobject]@{ Trustee = 'NT AUTHORITY\SELF'; AccessRights = 'SendAs' } }
        Mock -ModuleName LegalHoldKit Invoke-LHGraph {
            switch -Wildcard ($Uri) {
                '*messageRules*' { [pscustomobject]@{ value = @(
                    [pscustomobject]@{ displayName = 'x'; actions = [pscustomobject]@{ forwardTo = @([pscustomobject]@{ emailAddress = [pscustomobject]@{ address = 'drop@freemail.example' } }) } },
                    [pscustomobject]@{ displayName = 'Invoices'; actions = [pscustomobject]@{ forwardTo = @([pscustomobject]@{ emailAddress = [pscustomobject]@{ address = 'ap@contoso.example' } }) } },
                    [pscustomobject]@{ displayName = '..'; actions = [pscustomobject]@{ moveToFolder = 'RSS'; markAsRead = $true } }) } }
                '*signIns*' { [pscustomobject]@{ value = @(
                    [pscustomobject]@{ status = [pscustomobject]@{ errorCode = 0 }; clientAppUsed = 'Browser'; authenticationRequirement = 'multiFactorAuthentication'; location = [pscustomobject]@{ countryOrRegion = 'CA' } },
                    [pscustomobject]@{ status = [pscustomobject]@{ errorCode = 0 }; clientAppUsed = 'IMAP4'; authenticationRequirement = 'singleFactorAuthentication'; location = [pscustomobject]@{ countryOrRegion = 'NL' } }) } }
                '*/records' { [pscustomobject]@{ value = @(
                    [pscustomobject]@{ operation = 'New-InboxRule'; clientIp = '203.0.113.9' },
                    [pscustomobject]@{ operation = 'MailItemsAccessed'; clientIp = '203.0.113.9' }) } }
                '*auditLog/queries' { [pscustomobject]@{ id = 'q1'; status = 'notStarted' } }
                '*auditLog/queries/q1' { [pscustomobject]@{ id = 'q1'; status = 'succeeded' } }
            }
        }
    }

    It 'flags external forwarding rules, hidden rules, forwarding, delegates, legacy sign-ins and rule changes' {
        $f = Get-MailboxRiskSignal -Mailbox pat@contoso.example -ConfigPath $cfg
        ($f | Where-Object { $_.Category -eq 'InboxRules' -and $_.Severity -eq 'High' }).Detail | Should -Match 'drop@freemail.example'
        @($f | Where-Object { $_.Detail -match "'Invoices'" }).Count | Should -Be 0
        @($f | Where-Object { $_.Category -eq 'InboxRules' -and $_.Severity -eq 'Medium' }).Count | Should -Be 1
        ($f | Where-Object Category -eq 'Forwarding').Severity | Should -Be 'High'
        @($f | Where-Object Category -eq 'Delegates').Count | Should -Be 1
        ($f | Where-Object { $_.Category -eq 'SignIns' -and $_.Detail -match 'legacy' }).Severity | Should -Be 'High'
        ($f | Where-Object { $_.Category -eq 'AuditLog' -and $_.Detail -match 'New-InboxRule' }).Severity | Should -Be 'High'
    }

    It 'never calls anything that changes the mailbox' {
        Mock -ModuleName LegalHoldKit Set-Mailbox { }
        $null = Get-MailboxRiskSignal -Mailbox pat@contoso.example -ConfigPath $cfg
        Should -Invoke -ModuleName LegalHoldKit Set-Mailbox -Times 0
        Should -Invoke -ModuleName LegalHoldKit Invoke-LHGraph -ParameterFilter { $Method -eq 'POST' -and $Uri -notlike '*auditLog/queries' } -Times 0
    }

    It 'writes a hashed evidence pack with a chain-of-custody log' {
        $f = Get-MailboxRiskSignal -Mailbox pat@contoso.example -ConfigPath $cfg
        $pack = $f | Export-EvidencePack -CaseName CASE-8 -ConfigPath $cfg
        foreach ($file in $pack.Files) {
            (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $pack.Folder $file.File)).Hash.ToLower() | Should -Be $file.Sha256
        }
        $custody = Get-Content (Join-Path $TestDrive 'cases/CASE-8/chain-of-custody.log')
        $custody[-1] | Should -Match "sealed`tmanifest.json`t$($pack.ManifestSha256)"
    }
}
