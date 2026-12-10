function Invoke-AzCli {
    <#
    Every az call goes through here so that:
      - output is always JSON and parsed into objects,
      - a non-zero $LASTEXITCODE becomes a terminating error (native tools never throw on their own),
      - secrets never reach the screen or a log (Format-AzArgument masks them),
      - tests can mock ONE function instead of a native exe.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Arguments)
    Write-Verbose "az $(Format-AzArgument -Arguments $Arguments)"
    $all = & az @Arguments --only-show-errors --output json 2>&1
    # stderr (warnings, Python deprecation notices) arrives as ErrorRecords: keep it OUT of the JSON.
    $err = @($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }) -join ' '
    $out = @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
    if ($LASTEXITCODE -ne 0) { throw "az $($Arguments[0..2] -join ' ') failed (exit $LASTEXITCODE): $err $($out -join ' ')" }
    $text = ($out | Out-String).Trim()
    if (-not $text) { return }
    try { $text | ConvertFrom-Json -ErrorAction Stop }
    catch {
        # Anything printed before the JSON (a notice on stdout): parse from the first { or [ line.
        $start = [regex]::Match($text, '(?m)^\s*[\[{]')
        if ($start.Success) { $text.Substring($start.Index) | ConvertFrom-Json }
        else { Write-Verbose "az $($Arguments[0..2] -join ' ') succeeded with non-JSON output: $($text.Substring(0, [Math]::Min(200, $text.Length)))" }
    }
}

function Format-AzArgument {
    # The value after --admin-password (or any *password* / *secret* switch) is shown as ****.
    param([string[]]$Arguments)
    $shown = for ($i = 0; $i -lt $Arguments.Count; $i++) {
        if ($i -gt 0 -and $Arguments[$i - 1] -match '^--.*(password|secret)') { '****' } else { $Arguments[$i] }
    }
    $shown -join ' '
}
