function Undo-RunbookRun {
    <#
    .SYNOPSIS
        Reverses every target a run actually applied, newest first, using the run log.
    .EXAMPLE
        Undo-RunbookRun -RunLogPath .\logs\run-20261210-101500-1a2b3c4d.jsonl -PlanPath .\plans\plan-<id>.json
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$RunLogPath,
        [Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$PlanPath
    )
    $plan = Get-RunbookPlan -PlanPath $PlanPath
    $handler = Get-RunbookHandler -Name $plan.Handler
    $entries = @(Get-Content -Path $RunLogPath | ForEach-Object { $_ | ConvertFrom-Json })
    $runId = ($entries | Where-Object Event -eq 'Start' | Select-Object -First 1).RunId
    $applied = @($entries | Where-Object Event -eq 'Applied')
    [array]::Reverse($applied)
    foreach ($a in $applied) {
        $t = $plan.Targets | Where-Object { $_.Id -eq $a.Target } | Select-Object -First 1
        if ($PSCmdlet.ShouldProcess($t.Name, "Undo $($plan.Runbook)")) {
            & $handler.Undo -Target $t -RunId $runId
            Write-RunbookLog -Path $RunLogPath -Entry @{ Event = 'Undone'; Target = $t.Id }
        }
    }
}
