function Write-LabLog {
    <#
    .SYNOPSIS
    Writes a timestamped progress line for one lab system, and optionally to a log file.
    .DESCRIPTION
    Modern replacement for Write-Log in BigDemo_V7.ps1, which used four Write-Host calls.
    Uses Write-Information so output can be captured, silenced or redirected (6>).
    Set $env:DEMOLABKIT_LOG (or call with -LogPath) to also append to a file.
    .EXAMPLE
    Write-LabLog -SystemName DC1 -Message 'Promoting to domain controller'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SystemName,
        [Parameter(Mandatory)][string]$Message,
        [string]$LogPath = $env:DEMOLABKIT_LOG
    )

    $line = '{0} - [{1}]::{2}' -f (Get-Date -Format 'HH:mm:ss'), $SystemName, $Message
    Write-Information -MessageData $line -InformationAction Continue

    if ($LogPath) {
        Add-Content -Path $LogPath -Value $line
    }
}
