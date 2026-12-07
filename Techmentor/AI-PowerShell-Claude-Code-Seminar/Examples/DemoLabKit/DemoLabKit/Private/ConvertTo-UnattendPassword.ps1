function ConvertTo-UnattendPassword {
    <#
    .SYNOPSIS
    Encodes a password the way Windows Setup expects when PlainText is false.
    .DESCRIPTION
    Windows Setup reads Base64(UTF-16LE(password + elementName)). This is obfuscation, not
    encryption: anyone with the file can decode it. Delete unattend files after use.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][securestring]$Password,
        [string]$ElementName = 'AdministratorPassword'
    )

    $plain = [System.Net.NetworkCredential]::new('', $Password).Password
    [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($plain + $ElementName))
}
