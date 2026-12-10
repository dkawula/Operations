function Invoke-LegalHold {
    <#
    .SYNOPSIS
    Applies an APPROVED plan: litigation hold (Exchange Online), a Purview eDiscovery legal hold (Graph), or both.
    Checks approval and hash first. Use -WhatIf to see every step without changing anything.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param([Parameter(Mandatory)][string]$PlanPath, [Parameter(Mandatory)][string]$ConfigPath)
    $cfg = Import-LegalHoldConfig -Path $ConfigPath
    $plan = Get-Content -LiteralPath $PlanPath -Raw | ConvertFrom-Json
    if ((Get-LHPlanHash -Plan $plan) -ne $plan.Hash) { throw 'REFUSED: the plan was changed after approval.' }
    if (-not $plan.ApprovedBy) { throw 'REFUSED: this plan has not been approved. Run Approve-LegalHoldPlan as a second person.' }
    if ($plan.ApprovedBy -eq $plan.CreatedBy) { throw 'REFUSED: planner and approver are the same person.' }

    $results = [System.Collections.Generic.List[object]]::new()
    foreach ($a in @($plan.Actions)) {
        $r = [ordered]@{ Type = $a.Type; Target = $a.Target; Result = 'skipped' }
        switch ($a.Type) {
            'None' { $r.Result = 'nothing to do' }
            'LitigationHold' {
                if ($PSCmdlet.ShouldProcess($a.Target, 'Enable litigation hold')) {
                    $p = @{ Identity = $a.Target; LitigationHoldEnabled = $true; RetentionComment = "Case $($plan.CaseName)"; LitigationHoldOwner = (Get-LHOperator) }
                    if ("$($cfg.LitigationHoldDuration)" -ne 'Unlimited') { $p.LitigationHoldDuration = [int]$cfg.LitigationHoldDuration }
                    Set-Mailbox @p -ErrorAction Stop
                    $r.Result = 'hold on'
                }
            }
            'eDiscoveryHold' {
                if ($PSCmdlet.ShouldProcess($a.Target, "Create Purview case '$($plan.CaseName)' with a legal hold")) {
                    $case = Invoke-LHGraph -Method POST -Uri 'https://graph.microsoft.com/v1.0/security/cases/ediscoveryCases' -Body @{ displayName = $plan.CaseName; description = $plan.Reason }
                    $hold = Invoke-LHGraph -Method POST -Uri "https://graph.microsoft.com/v1.0/security/cases/ediscoveryCases/$($case.id)/legalHolds" -Body @{ displayName = "$($plan.CaseName) hold"; description = $plan.Reason }
                    $null = Invoke-LHGraph -Method POST -Uri "https://graph.microsoft.com/v1.0/security/cases/ediscoveryCases/$($case.id)/legalHolds/$($hold.id)/userSources" -Body @{ email = $a.Target; includedSources = 'mailbox' }
                    $r.Result = 'hold on'; $r.CaseId = $case.id; $r.HoldId = $hold.id
                }
            }
        }
        if ($WhatIfPreference -and $r.Result -eq 'skipped') { $r.Result = 'what if' }
        Write-LegalHoldLog -LogPath $cfg.LogPath -Entry @{ action = 'hold'; case = $plan.CaseName; type = $a.Type; target = $a.Target; result = $r.Result; hash = $plan.Hash; whatIf = [bool]$WhatIfPreference }
        $results.Add([pscustomobject]$r)
    }
    $results.ToArray()
}
