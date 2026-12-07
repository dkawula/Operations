function Invoke-LabApi {
    <#
    .SYNOPSIS
    Calls an Azure or Graph REST API with a token from the isolated az profile. Azure writes only inside the lab resource group. Retries 429 and 503, never prints the token, logs the call.
    .EXAMPLE
    Invoke-LabApi -Uri "https://management.azure.com/subscriptions/$subId/resourcegroups?api-version=2021-04-01"
    .EXAMPLE
    Invoke-LabApi -Uri 'https://graph.microsoft.com/v1.0/me' -Resource 'https://graph.microsoft.com'
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][uri]$Uri,
        [ValidateSet('GET', 'POST', 'PATCH', 'PUT', 'DELETE')][string]$Method = 'GET',
        [string]$Resource = 'https://management.azure.com',
        [object]$Body,
        [int]$MaxRetries = 3,
        [string]$LogPath = '~/.connectkit/logs',
        # The fence: Azure (ARM) writes are only allowed inside this resource group.
        [string]$LabResourceGroup = 'rg-seminar-lab'
    )
    if ($Uri.Scheme -ne 'https') { throw 'Only https endpoints are allowed.' }
    if ($Method -ne 'GET' -and $Uri.Host -eq 'management.azure.com') {
        $inLab = $Uri.AbsolutePath -match ('(?i)/resourceGroups/' + [regex]::Escape($LabResourceGroup) + '(/|$)')
        if (-not $inLab) {
            Write-ConnectionLog -LogPath $LogPath -Entry @{ event = 'api'; method = $Method; host = $Uri.Host; path = $Uri.AbsolutePath; result = 'refused: outside lab resource group' }
            throw "Refusing $Method on '$($Uri.AbsolutePath)': Azure writes are only allowed inside the lab resource group '$LabResourceGroup'."
        }
    }
    if ($Method -ne 'GET' -and -not $PSCmdlet.ShouldProcess($Uri.AbsoluteUri, $Method)) { return }
    $token = Get-AzAccessToken -Resource $Resource
    $req = @{ Uri = $Uri; Method = $Method; Headers = @{ Authorization = "Bearer $token" }; ErrorAction = 'Stop' }
    if ($null -ne $Body) { $req.Body = ($Body | ConvertTo-Json -Depth 10); $req.ContentType = 'application/json' }
    for ($i = 0; ; $i++) {
        try {
            $r = Invoke-RestMethod @req
            Write-ConnectionLog -LogPath $LogPath -Entry @{ event = 'api'; method = $Method; host = $Uri.Host; path = $Uri.AbsolutePath; result = 'ok'; attempt = $i + 1 }
            return $r
        } catch {
            $code = 0
            if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
            if ($code -in 429, 503 -and $i -lt $MaxRetries) {
                $wait = [math]::Pow(2, $i)
                Write-Verbose "HTTP $code, retry $($i + 1) in $wait s"
                Start-Sleep -Seconds $wait
                continue
            }
            Write-ConnectionLog -LogPath $LogPath -Entry @{ event = 'api'; method = $Method; host = $Uri.Host; path = $Uri.AbsolutePath; result = "error $code"; attempt = $i + 1 }
            throw
        }
    }
}
