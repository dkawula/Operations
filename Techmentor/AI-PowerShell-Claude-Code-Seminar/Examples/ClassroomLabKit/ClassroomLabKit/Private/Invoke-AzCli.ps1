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
    $out = & az @Arguments --only-show-errors --output json 2>&1
    if ($LASTEXITCODE -ne 0) { throw "az $($Arguments[0..2] -join ' ') failed (exit $LASTEXITCODE): $out" }
    $text = ($out | Out-String).Trim()
    if ($text) { $text | ConvertFrom-Json }
}

function Format-AzArgument {
    # The value after --admin-password (or any *password* / *secret* switch) is shown as ****.
    param([string[]]$Arguments)
    $shown = for ($i = 0; $i -lt $Arguments.Count; $i++) {
        if ($i -gt 0 -and $Arguments[$i - 1] -match '^--.*(password|secret)') { '****' } else { $Arguments[$i] }
    }
    $shown -join ' '
}
