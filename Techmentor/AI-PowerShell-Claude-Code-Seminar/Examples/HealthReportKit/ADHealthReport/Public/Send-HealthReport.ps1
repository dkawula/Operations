function Send-HealthReport {
    <#
    .SYNOPSIS
        Mails the HTML report through Microsoft Graph (Send-MgUserMail). No SMTP password anywhere.
    .DESCRIPTION
        Replaces Send-MailMessage / Net.Mail.SmtpClient with a hardcoded relay password.
        Send-MailMessage is obsolete; Microsoft recommends Graph or another modern client.
        Needs an existing Graph connection with Mail.Send (Connect-MgGraph). Supports -WhatIf.
    .EXAMPLE
        Send-HealthReport -From reports@contoso.example -To helpdesk@contoso.example -Subject 'AD health' -Html $html -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string]$From,
        [Parameter(Mandatory)] [string[]]$To,
        [Parameter(Mandatory)] [string]$Subject,
        [Parameter(Mandatory)] [string]$Html
    )
    if (-not (Get-Command -Name Send-MgUserMail -ErrorAction SilentlyContinue)) {
        throw 'Microsoft.Graph.Users.Actions is not installed. Run: Install-Module Microsoft.Graph.Users.Actions -Scope CurrentUser'
    }
    $message = @{
        Message         = @{
            Subject      = $Subject
            Body         = @{ ContentType = 'HTML'; Content = $Html }
            ToRecipients = @($To | ForEach-Object { @{ EmailAddress = @{ Address = $_ } } })
        }
        SaveToSentItems = $true
    }
    if ($PSCmdlet.ShouldProcess(($To -join ', '), "Send '$Subject' as $From")) {
        Send-MgUserMail -UserId $From -BodyParameter $message -ErrorAction Stop
    }
}
