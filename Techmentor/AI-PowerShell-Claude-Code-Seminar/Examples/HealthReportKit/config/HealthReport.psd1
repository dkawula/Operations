# Everything that used to be hardcoded in Weekly-Health-Report.ps1 lives here.
# No passwords: mail goes through Microsoft Graph with your own sign-in or an app registration.
@{
    # Leave empty to discover every DC in the current forest.
    DomainControllers = @()

    # Services checked on every DC.
    Services          = @('NTDS', 'DNS', 'DFSR', 'Netlogon', 'W32Time')

    Report            = @{
        Title      = 'Weekly Active Directory Health Report'
        OutputPath = ''     # empty = ~/Reports/ADHealth. Or a path such as 'C:\Reports\ADHealth'
    }

    Mail              = @{
        Enabled = $false                      # turn on after Lab 10 (Graph)
        From    = 'reports@contoso.example'   # a mailbox you are allowed to send as
        To      = @('helpdesk@contoso.example')
    }
}
