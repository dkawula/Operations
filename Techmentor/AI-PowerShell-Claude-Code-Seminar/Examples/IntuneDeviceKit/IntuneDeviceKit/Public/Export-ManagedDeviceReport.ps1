function Export-ManagedDeviceReport {
    <#
    .SYNOPSIS
        Writes device objects to CSV (default) or JSON.
    .EXAMPLE
        Get-StaleManagedDevice | Export-ManagedDeviceReport -Path .\stale.json -Format Json
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipeline)] [object[]]$InputObject,
        [Parameter(Mandatory)] [string]$Path,
        [ValidateSet('Csv', 'Json')] [string]$Format = 'Csv'
    )
    begin { $rows = [System.Collections.Generic.List[object]]::new() }
    process { foreach ($o in $InputObject) { $rows.Add($o) } }
    end {
        if ($PSCmdlet.ShouldProcess($Path, "Write $($rows.Count) device(s) as $Format")) {
            if ($Format -eq 'Csv') { $rows | Export-Csv -Path $Path -NoTypeInformation -Encoding UTF8 }
            else { $rows | ConvertTo-Json -Depth 4 | Set-Content -Path $Path -Encoding UTF8 }
        }
        Get-Item -Path $Path -ErrorAction SilentlyContinue
    }
}
