function New-LegalHoldPlan {
    <#
    .SYNOPSIS
    READ-ONLY. Looks up the mailbox and its current holds, and writes a plan of exactly what the hold step will do,
    with a SHA-256 hash. Nothing in the tenant changes. With -WhatIf it returns the plan and writes no file.
    .EXAMPLE
    New-LegalHoldPlan -Mailbox pat@contoso.example -CaseName 'CASE-2026-014' -Reason 'Counsel request 2026-12-09' -ConfigPath ./config/LegalHold.Config.psd1
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Mailbox,
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9][A-Za-z0-9 ._-]{2,60}$')][string]$CaseName,
        [Parameter(Mandatory)][string]$Reason,
        [Parameter(Mandatory)][string]$ConfigPath,
        [ValidateSet('Litigation', 'eDiscovery', 'Both')][string]$Method
    )
    $cfg = Import-LegalHoldConfig -Path $ConfigPath
    if (-not $Method) { $Method = $cfg.HoldMethod }

    $mbx = Get-Mailbox -Identity $Mailbox -ErrorAction Stop
    $current = [ordered]@{
        UserPrincipalName     = [string]$mbx.UserPrincipalName
        PrimarySmtpAddress    = [string]$mbx.PrimarySmtpAddress
        LitigationHoldEnabled = [bool]$mbx.LitigationHoldEnabled
        InPlaceHolds          = @($mbx.InPlaceHolds)
    }
    $actions = [System.Collections.Generic.List[object]]::new()
    if ($Method -in 'Litigation', 'Both') {
        if ($current.LitigationHoldEnabled) {
            $actions.Add([pscustomobject]@{ Type = 'None'; Target = $current.PrimarySmtpAddress; Note = 'Litigation hold already on; nothing to change.' })
        } else {
            $actions.Add([pscustomobject]@{ Type = 'LitigationHold'; Target = $current.PrimarySmtpAddress; Note = "Set-Mailbox -LitigationHoldEnabled, duration $($cfg.LitigationHoldDuration)" })
        }
    }
    if ($Method -in 'eDiscovery', 'Both') {
        $actions.Add([pscustomobject]@{ Type = 'eDiscoveryHold'; Target = $current.PrimarySmtpAddress; Note = "Purview case '$CaseName' + legal hold + mailbox source" })
    }

    $plan = [pscustomobject][ordered]@{
        PlanId = [guid]::NewGuid().ToString(); CaseName = $CaseName; Mailbox = $current.PrimarySmtpAddress
        Method = $Method; Reason = $Reason; CurrentState = $current; Actions = $actions.ToArray()
        CreatedBy = Get-LHOperator; CreatedAt = [DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) + 'Z'
        Hash = $null; ApprovedBy = $null; ApprovedAt = $null
    }
    $plan.Hash = Get-LHPlanHash -Plan $plan

    $caseDir = Join-Path $cfg.CasePath $CaseName
    $file = Join-Path $caseDir "plan-$($plan.PlanId).json"
    Write-LegalHoldLog -LogPath $cfg.LogPath -Entry @{ action = 'plan'; case = $CaseName; mailbox = $plan.Mailbox; method = $Method; hash = $plan.Hash; whatIf = [bool]$WhatIfPreference }
    if ($PSCmdlet.ShouldProcess($file, 'Write legal-hold plan')) {
        if (-not (Test-Path -LiteralPath $caseDir)) { New-Item -ItemType Directory -Path $caseDir -Force | Out-Null }
        $plan | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8
        Write-Information "Plan written: $file  (hash $($plan.Hash)). A second person approves it with Approve-LegalHoldPlan." -InformationAction Continue
        return Get-Item -LiteralPath $file
    }
    $plan
}
