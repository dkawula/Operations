# Each handler has three parts: Discover (read-only), Apply (one target), Undo (one target).
# Add a handler here and in Get-RunbookHandler. Runbook files can only pick from this list.

function Get-StaleComputerTarget {
    [CmdletBinding()]
    param([hashtable]$Parameters)
    $cutoff = (Get-Date).AddDays(-[int]$Parameters.InactiveDays)
    Get-ADComputer -Filter { Enabled -eq $true -and LastLogonDate -lt $cutoff } -SearchBase $Parameters.SearchBase -Properties LastLogonDate -ErrorAction Stop |
        ForEach-Object { [pscustomobject]@{ Id = $_.DistinguishedName; Name = $_.Name; Detail = "Last logon $($_.LastLogonDate)" } }
}

function Invoke-StaleComputerApply {
    [CmdletBinding()]
    param([pscustomobject]$Target, [string]$RunId)
    Disable-ADAccount -Identity $Target.Id -ErrorAction Stop
    Set-ADComputer -Identity $Target.Id -Description "Disabled by runbook run $RunId" -ErrorAction Stop
}

function Invoke-StaleComputerUndo {
    [CmdletBinding()]
    param([pscustomobject]$Target, [string]$RunId)
    Enable-ADAccount -Identity $Target.Id -ErrorAction Stop
    Set-ADComputer -Identity $Target.Id -Description "Re-enabled by undo of run $RunId" -ErrorAction Stop
}

function Get-RunbookHandler {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)
    $table = @{
        StaleComputer = @{ Discover = 'Get-StaleComputerTarget'; Apply = 'Invoke-StaleComputerApply'; Undo = 'Invoke-StaleComputerUndo' }
    }
    if (-not $table.ContainsKey($Name)) { throw "Unknown runbook handler '$Name'. Known: $($table.Keys -join ', ')" }
    $table[$Name]
}
