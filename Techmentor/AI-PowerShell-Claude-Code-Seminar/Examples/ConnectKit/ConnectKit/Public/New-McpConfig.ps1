function New-McpConfig {
    <#
    .SYNOPSIS
    Writes a project .mcp.json with Microsoft Learn (docs) and, optionally, the Azure MCP Server in read-only mode.
    .DESCRIPTION
    The Azure MCP Server signs in with your existing Azure CLI login, so it follows $env:AZURE_CONFIG_DIR:
    start Claude Code from a window where Use-IsolatedAzProfile has run. No keys go in the file.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string]$Path = './.mcp.json',
        [switch]$IncludeAzure,
        [string[]]$AzureNamespace = @('group', 'storage'),
        [switch]$WindowsNpx
    )
    $servers = [ordered]@{
        'microsoft-learn' = [ordered]@{ type = 'http'; url = 'https://learn.microsoft.com/api/mcp' }
    }
    if ($IncludeAzure) {
        $a = @('-y', '@azure/mcp@latest', 'server', 'start', '--read-only')
        foreach ($n in $AzureNamespace) { $a += @('--namespace', $n) }
        $cmd = 'npx'
        if ($WindowsNpx) { $cmd = 'cmd'; $a = @('/c', 'npx') + $a }
        $servers['azure'] = [ordered]@{ type = 'stdio'; command = $cmd; args = $a }
    }
    $json = [ordered]@{ mcpServers = $servers } | ConvertTo-Json -Depth 6
    if ($PSCmdlet.ShouldProcess($Path, 'Write .mcp.json')) { Set-Content -Path $Path -Value $json -Encoding utf8 }
    $json
}
