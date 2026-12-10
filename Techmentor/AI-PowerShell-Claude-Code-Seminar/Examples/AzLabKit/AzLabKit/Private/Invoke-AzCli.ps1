function Invoke-AzCli {
    <#
    Every az call goes through here so that:
      - output is always JSON and parsed into objects,
      - a non-zero $LASTEXITCODE becomes a terminating error (native tools never throw on their own),
      - tests can mock ONE function instead of a native exe.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Arguments)
    $shown = for ($i = 0; $i -lt $Arguments.Count; $i++) { if ($i -gt 0 -and $Arguments[$i - 1] -match '^--.*(password|secret)') { '****' } else { $Arguments[$i] } }
    Write-Verbose "az $($shown -join ' ')"      # never print the VM password
    $out = & az @Arguments --only-show-errors --output json 2>&1
    if ($LASTEXITCODE -ne 0) { throw "az $($Arguments[0..1] -join ' ') failed (exit $LASTEXITCODE): $out" }
    $text = ($out | Out-String).Trim()
    if ($text) { $text | ConvertFrom-Json }
}
