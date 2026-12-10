# Legacy sample for the ScriptReview tests. Every line here is wrong on purpose.
function checkdisk($server)
{
    $r = gwmi Win32_LogicalDisk -ComputerName $server
    return $r
}

$adminPassword = "Summer2019!"
$servers = gc "C:\Scripts\servers.txt"
$report = @()
foreach ($s in $servers) {
    $report += checkdisk $s   
}
$report | ? { $_.FreeSpace -lt 1GB } | select DeviceID, FreeSpace | ft
try { Remove-Item "\\fs01\drop\old.csv" } catch { }
Write-Host “Done”
Invoke-Expression "ipconfig /all"
