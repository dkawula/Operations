function ConvertFrom-JwtPayload {
    <#
    .SYNOPSIS
    Decodes the middle (claims) part of a JWT access token. Reads it; does not validate the signature.
    .NOTES
    Use it to inspect your OWN token (amr, scp, roles, tid). Never paste a token into a chat or a log.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory, ValueFromPipeline)][string]$Token)
    process {
        $parts = $Token.Split('.')
        if ($parts.Count -lt 2) { throw 'Not a JWT: expected header.payload.signature.' }
        $p = $parts[1].Replace('-', '+').Replace('_', '/')
        switch ($p.Length % 4) { 2 { $p += '==' } 3 { $p += '=' } 1 { throw 'Not a JWT: bad base64url length.' } }
        [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($p)) | ConvertFrom-Json
    }
}
