function Write-LabLog {
    # One line per step, to the console AND to logs\<lab>.log, so a parallel build can be followed lab by lab.
    # Write-Host on purpose: it is the one stream PowerShell 7 shows live from ForEach-Object -Parallel runspaces
    # (Write-Information/Write-Verbose records are collected, not displayed, unless the caller opts in).
    param([string]$Lab, [string]$Message, [string]$LogFolder, [ValidateSet('Info', 'Start', 'Done', 'Wait', 'Fail')] [string]$Kind = 'Info')
    $line = "$(Get-Date -Format 'HH:mm:ss') [$Lab] $Message"
    $color = @{ Info = 'Gray'; Start = 'Cyan'; Done = 'Green'; Wait = 'DarkYellow'; Fail = 'Red' }[$Kind]
    Write-Host $line -ForegroundColor $color
    if ($LogFolder) { Add-Content -Path (Join-Path $LogFolder "$Lab.log") -Value $line }
}
