function ConvertTo-HealthReportHtml {
    <#
    .SYNOPSIS
        Turns Get-DCHealth results into one self-contained HTML page.
    .EXAMPLE
        Get-DCHealth -ComputerName DC01 -Service NTDS | ConvertTo-HealthReportHtml -Title 'AD Health'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [object[]]$InputObject,

        [string]$Title = 'Active Directory Health Report',

        [datetime]$GeneratedAt = (Get-Date)
    )
    begin { $rows = [System.Collections.Generic.List[object]]::new() }
    process { foreach ($o in $InputObject) { $rows.Add($o) } }
    end {
        $bad = @($rows | Where-Object { -not $_.Healthy }).Count
        $summary = "All $($rows.Count) domain controllers healthy."
        if ($bad -gt 0) { $summary = "$bad of $($rows.Count) domain controllers need attention." }

        $style = @'
<style>
body{font-family:Segoe UI,Arial,sans-serif;color:#111827}
table{border-collapse:collapse}
th{background:#0F1B2D;color:#fff;padding:6px 10px;text-align:left}
td{border-bottom:1px solid #E4E1D8;padding:6px 10px}
.bad{color:#C42B1C;font-weight:600}
</style>
'@
        $table = $rows | Select-Object -Property * -ExcludeProperty Error | ConvertTo-Html -Fragment
        $table = $table -replace '<td>(Stopped|NotFound|Unknown|False)</td>', '<td class="bad">$1</td>'
        $encodedTitle = [System.Net.WebUtility]::HtmlEncode($Title)
        $stamp = $GeneratedAt.ToString('yyyy-MM-dd HH:mm')
        "<html><head><meta charset='utf-8'><title>$encodedTitle</title>$style</head><body><h1>$encodedTitle</h1><p>$summary Generated $stamp.</p>$($table -join "`n")</body></html>"
    }
}
