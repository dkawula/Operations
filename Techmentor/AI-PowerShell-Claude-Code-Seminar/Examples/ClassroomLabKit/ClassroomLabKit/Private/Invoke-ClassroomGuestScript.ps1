function Invoke-ClassroomGuestScript {
    <#
    .SYNOPSIS
        Runs one guest script INSIDE a lab VM as SYSTEM through az vm run-command: no RDP, no WinRM, no open port.
    .DESCRIPTION
        The values the script needs ($DomainName, $LabPassword, ...) are written as single-quoted lines at the top of a
        temporary copy, so $ signs in a password ('$$' is a PowerShell automatic variable!) arrive exactly as typed.
        The copy is passed as @file (never inlined on the command line: big scripts overflow it) and deleted straight after.
        -Attach drops extra files into the VM first (path in the VM = local file). The guest script ends with one line
        CLABRESULT:{json}, which comes back as .Data.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$ResourceGroup,
        [Parameter(Mandatory)] [string]$VmName,
        [Parameter(Mandatory)] [string]$ScriptPath,
        [hashtable]$Values = @{},
        [securestring]$Password,
        [hashtable]$Attach = @{}
    )
    $q = { param($s) "'" + ([string]$s -replace "'", "''") + "'" }
    $header = [System.Collections.Generic.List[string]]::new()
    $header.Add('# ---- values added by Invoke-ClassroomGuestScript ----')
    foreach ($k in ($Values.Keys | Sort-Object)) { $header.Add("`$$k = $(& $q $Values[$k])") }
    $plain = $null
    if ($Password) {
        $plain = [System.Net.NetworkCredential]::new('', $Password).Password
        $header.Add("`$LabPassword = $(& $q $plain)")
    }
    foreach ($target in ($Attach.Keys | Sort-Object)) {
        $content = Get-Content -LiteralPath $Attach[$target] -Raw
        if ($content -match "(?m)^'@") { throw "Attached file $($Attach[$target]) contains a line starting with '@ and can't be embedded." }
        $header.Add("New-Item -ItemType Directory -Force -Path $(& $q (Split-Path $target -Parent)) | Out-Null")
        $header.Add("Set-Content -LiteralPath $(& $q $target) -Encoding UTF8 -Value @'")
        $header.Add($content.TrimEnd())
        $header.Add("'@")
    }
    $header.Add('# ---- end of added values ----')
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("clab-" + [guid]::NewGuid().ToString('N') + '.ps1')
    try {
        Set-Content -LiteralPath $tmp -Encoding UTF8 -Value (($header -join "`n") + "`n" + (Get-Content -LiteralPath $ScriptPath -Raw))
        $r = Invoke-AzCli -Arguments @('vm', 'run-command', 'invoke', '--resource-group', $ResourceGroup, '--name', $VmName,
            '--command-id', 'RunPowerShellScript', '--scripts', "@$tmp")
    }
    finally {
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        $plain = $null
    }
    $std = ($r.value | Where-Object { $_.code -like '*StdOut*' } | Select-Object -First 1).message
    $err = ($r.value | Where-Object { $_.code -like '*StdErr*' } | Select-Object -First 1).message
    $line = @("$std" -split "`r?`n" | Where-Object { $_ -like 'CLABRESULT:*' }) | Select-Object -Last 1
    $data = if ($line) { $line.Substring(11) | ConvertFrom-Json } else { $null }
    [pscustomobject]@{ VmName = $VmName; Ok = [bool]($data -and $data.ok); Data = $data; StdOut = $std; StdErr = $err }
}
