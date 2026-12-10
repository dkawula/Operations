function Export-EvidencePack {
    <#
    .SYNOPSIS
    Writes the findings to the case folder as JSON + CSV per category, a manifest with a SHA-256 for every file,
    and a chain-of-custody line for each file. Local files only; nothing in the tenant changes.
    .EXAMPLE
    Get-MailboxRiskSignal -Mailbox pat@contoso.example -ConfigPath $cfg | Export-EvidencePack -CaseName CASE-2026-014 -ConfigPath $cfg
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipeline)][object[]]$Finding,
        [Parameter(Mandatory)][string]$CaseName,
        [Parameter(Mandatory)][string]$ConfigPath
    )
    begin { $all = [System.Collections.Generic.List[object]]::new() }
    process { foreach ($x in $Finding) { $all.Add($x) } }
    end {
        $cfg = Import-LegalHoldConfig -Path $ConfigPath
        $stamp = [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss')
        $dir = Join-Path (Join-Path $cfg.CasePath $CaseName) "evidence-$stamp"
        if (-not $PSCmdlet.ShouldProcess($dir, "Write evidence pack ($($all.Count) findings)")) { return }
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $custody = Join-Path (Join-Path $cfg.CasePath $CaseName) 'chain-of-custody.log'
        $files = [System.Collections.Generic.List[object]]::new()
        foreach ($g in ($all | Group-Object -Property Category)) {
            $json = Join-Path $dir "$($g.Name).json"
            $csv = Join-Path $dir "$($g.Name).csv"
            $g.Group | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $json -Encoding UTF8
            $g.Group | Select-Object Category, Severity, Detail | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
            foreach ($p in $json, $csv) {
                $h = Get-LHSha256 -Path $p
                $files.Add([pscustomobject]@{ File = (Split-Path $p -Leaf); Sha256 = $h; Bytes = (Get-Item -LiteralPath $p).Length })
                Add-Content -LiteralPath $custody -Encoding UTF8 -Value ("{0}Z`t{1}`tcreated`t{2}`t{3}" -f [DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss'), (Get-LHOperator), (Split-Path $p -Leaf), $h)
            }
        }
        $manifest = [pscustomobject]@{ Case = $CaseName; CreatedBy = (Get-LHOperator); CreatedAt = $stamp; Findings = $all.Count; Files = $files.ToArray() }
        $mPath = Join-Path $dir 'manifest.json'
        $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $mPath -Encoding UTF8
        $mHash = Get-LHSha256 -Path $mPath
        Add-Content -LiteralPath $custody -Encoding UTF8 -Value ("{0}Z`t{1}`tsealed`tmanifest.json`t{2}" -f [DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss'), (Get-LHOperator), $mHash)
        Write-LegalHoldLog -LogPath $cfg.LogPath -Entry @{ action = 'evidence'; case = $CaseName; folder = $dir; files = $files.Count; manifestSha256 = $mHash }
        [pscustomobject]@{ Folder = $dir; Manifest = $mPath; ManifestSha256 = $mHash; Files = $files.ToArray() }
    }
}
