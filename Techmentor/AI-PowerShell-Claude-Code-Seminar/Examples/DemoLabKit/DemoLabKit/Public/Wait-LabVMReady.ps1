function Wait-LabVMReady {
    <#
    .SYNOPSIS
    Waits until a VM answers over PowerShell Direct, or times out.
    .DESCRIPTION
    Modernized Wait-PSDirect (copied 17 times across 8 dkawula repos). The original looped
    forever if the VM never came up; this one has a timeout and throws a clear error.
    .EXAMPLE
    Wait-LabVMReady -VMName DC1 -Credential $cred -TimeoutSeconds 600
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$VMName,
        [Parameter(Mandatory)][pscredential]$Credential,
        [ValidateRange(5, 7200)][int]$TimeoutSeconds = 900,
        [ValidateRange(1, 60)][int]$PollSeconds = 5
    )

    Write-LabLog -SystemName $VMName -Message "Waiting for PowerShell Direct as $($Credential.UserName)"
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)

    while ((Get-Date) -lt $deadline) {
        $answer = $null
        try {
            $answer = Invoke-Command -VMName $VMName -Credential $Credential -ScriptBlock { 'ready' } -ErrorAction Stop
        }
        catch {
            Write-Verbose "[$VMName] not ready yet: $($_.Exception.Message)"
        }
        if ($answer -eq 'ready') {
            Write-LabLog -SystemName $VMName -Message 'PowerShell Direct is ready'
            return
        }
        Start-Sleep -Seconds $PollSeconds
    }

    throw "[$VMName] did not answer over PowerShell Direct within $TimeoutSeconds seconds."
}
