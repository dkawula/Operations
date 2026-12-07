function Invoke-ADHealthReport {
    <#
    .SYNOPSIS
        End to end: read config, check every DC, write the HTML file, optionally mail it.
    .EXAMPLE
        Invoke-ADHealthReport -ConfigPath .\config\HealthReport.psd1 -WhatIf
    .EXAMPLE
        Invoke-ADHealthReport -ConfigPath .\config\HealthReport.psd1 -Verbose
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string]$ConfigPath
    )
    $cfg = Import-HealthConfig -Path $ConfigPath
    $dcs = Get-DomainControllerList -Configured $cfg.DomainControllers
    $results = @(Get-DCHealth -ComputerName $dcs -Service $cfg.Services)
    $html = $results | ConvertTo-HealthReportHtml -Title $cfg.Report.Title

    # Empty OutputPath = a Reports folder in your home folder (works on Windows and Mac).
    $outDir = if ($cfg.Report.OutputPath) { $cfg.Report.OutputPath } else { [IO.Path]::Combine($HOME, 'Reports', 'ADHealth') }
    $file = [IO.Path]::Combine($outDir, ('ADHealth-{0:yyyyMMdd-HHmm}.html' -f (Get-Date)))
    if ($PSCmdlet.ShouldProcess($file, 'Write report')) {
        $null = New-Item -Path $outDir -ItemType Directory -Force
        Set-Content -Path $file -Value $html -Encoding UTF8
        Write-Verbose "Report written to $file"
    }
    if ($cfg.Mail.Enabled) {
        $subject = '{0} - {1:yyyy-MM-dd}' -f $cfg.Report.Title, (Get-Date)
        Send-HealthReport -From $cfg.Mail.From -To $cfg.Mail.To -Subject $subject -Html $html
    }
    $results
}
