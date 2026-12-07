# PowerShell half of the cross-language pair. Same contract as python/netlogon.py:
# both are tested against fixtures/netlogon.log and fixtures/expected.json.

$script:MissingPattern = '^(?<date>\d{2}/\d{2}) (?<time>\d{2}:\d{2}:\d{2}) \[\d+\] (?<domain>[^:\s]+): NO_CLIENT_SITE: (?<computer>\S+) (?<ip>\d{1,3}(?:\.\d{1,3}){3})\s*$'
$script:AnyEntryPattern = '^\d{2}/\d{2} \d{2}:\d{2}:\d{2} \[\d+\]'

function ConvertFrom-NetlogonLog {
    <#
    .SYNOPSIS
        Parses NETLOGON.LOG text into missing-subnet clients, suggested /24 subnets and counts.
    .DESCRIPTION
        Replaces the ConvertFrom-Csv -Delimiter ' ' approach in Missing_AD_Subnets_Report.ps1,
        which detected the log format and then overwrote its own choice on the next line.
        A regex per line is explicit, testable, and identical to the Python version.
    .EXAMPLE
        Get-Content \\DC01\admin$\debug\netlogon.log | ConvertFrom-NetlogonLog
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowEmptyString()]
        [string[]]$Line
    )
    begin {
        $clients = [ordered]@{}
        $other = 0
        $unparsed = 0
    }
    process {
        foreach ($l in $Line) {
            if ([string]::IsNullOrWhiteSpace($l)) { continue }
            $m = [regex]::Match($l, $script:MissingPattern)
            if ($m.Success) {
                $key = '{0}|{1}' -f $m.Groups['computer'].Value, $m.Groups['ip'].Value
                if ($clients.Contains($key)) { $clients[$key].count++ }
                else {
                    $clients[$key] = [ordered]@{
                        computer   = $m.Groups['computer'].Value
                        ip         = $m.Groups['ip'].Value
                        domain     = $m.Groups['domain'].Value
                        first_seen = '{0} {1}' -f $m.Groups['date'].Value, $m.Groups['time'].Value
                        count      = 1
                    }
                }
            }
            elseif ($l -match $script:AnyEntryPattern) { $other++ }
            else { $unparsed++ }
        }
    }
    end {
        $missing = @($clients.Values | Sort-Object -Property @{ Expression = { ConvertTo-IpSortKey $_.ip } }, computer)
        $subnets = @($missing | Group-Object -Property { ($_.ip -split '\.')[0..2] -join '.' } |
            ForEach-Object { [ordered]@{ subnet = "$($_.Name).0/24"; clients = $_.Count; _key = (ConvertTo-IpSortKey "$($_.Name).0") } } |
            Sort-Object -Property { $_._key } |
            ForEach-Object { [ordered]@{ subnet = $_.subnet; clients = $_.clients } })
        [pscustomobject]@{
            missing           = $missing
            suggested_subnets = $subnets
            other_errors      = $other
            unparsed          = $unparsed
        }
    }
}

function ConvertTo-IpSortKey {
    # 10.20.3.4 -> 010020003004 so IPs sort numerically, not alphabetically.
    param([string]$Ip)
    -join ($Ip -split '\.' | ForEach-Object { ([int]$_).ToString('000') })
}

Export-ModuleMember -Function ConvertFrom-NetlogonLog
