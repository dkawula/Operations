function Write-LabLog {
    # One line per step, to the screen AND to logs\<lab>.log, so a parallel build can be followed lab by lab.
    param([string]$Lab, [string]$Message, [string]$LogFolder)
    $line = "$(Get-Date -Format 'HH:mm:ss') [$Lab] $Message"
    Write-Information $line -InformationAction Continue
    if ($LogFolder) { Add-Content -Path (Join-Path $LogFolder "$Lab.log") -Value $line }
}
