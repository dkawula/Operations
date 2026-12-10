function Get-DiskStatus {
    param([long]$FreeBytes, [long]$SizeBytes)
    $pct = [math]::Round($FreeBytes / $SizeBytes * 100)
    if ($pct -lt 10) { 'Critical' } elseif ($pct -lt 20) { 'Warning' } else { 'OK' }
}
