# The apps the seminar builds on (Day 1, M3). Created with:
#   New-AppRegistrationSet -ConfigPath .\config\seminar-apps.psd1 -WhatIf     # look first
#   New-AppRegistrationSet -ConfigPath .\config\seminar-apps.psd1             # then for real, in a TEST tenant
# Permission NAMES, not GUIDs. No client secrets, ever: people sign in interactively,
# scheduled jobs use a certificate.
@{
    Apps = @(
        @{
            # Day 1-2: every interactive script signs in through this app, so a Conditional Access
            # policy can require MFA for it and the sign-in log shows exactly who ran what.
            DisplayName              = 'Seminar - Admin Scripts'
            Purpose                  = 'Interactive admin scripts: reports, Intune, investigations'
            SignInAudience           = 'AzureADMyOrg'
            PublicClientRedirectUris = @('http://localhost')
            AllowDeviceCode          = $true
            DelegatedPermissions     = @('User.Read', 'User.Read.All', 'AuditLog.Read.All',
                                         'DeviceManagementManagedDevices.Read.All',
                                         # Only requested by Connect-IntuneKit -Mode Act (sync, lock, retire, wipe):
                                         'DeviceManagementManagedDevices.PrivilegedOperations.All')
        }
        @{
            # Day 2, M8: the scheduled health and device reports. Runs with no one signed in.
            DisplayName            = 'Seminar - Scheduled Reports'
            Purpose                = 'App-only reports on a schedule'
            SignInAudience         = 'AzureADMyOrg'
            ApplicationPermissions = @('User.Read.All', 'DeviceManagementManagedDevices.Read.All')   # needs admin consent
            CreateCertificate      = $true
            CertificateMonths      = 6
        }
        @{
            # Day 2, M9: the fenced Azure lab. Contributor on the lab resource group ONLY.
            DisplayName              = 'Seminar - Azure Lab'
            Purpose                  = 'Build and tear down the lab resource group'
            SignInAudience           = 'AzureADMyOrg'
            PublicClientRedirectUris = @('http://localhost')
            AllowDeviceCode          = $true
            DelegatedPermissions     = @('User.Read')
            AzureRoles               = @(@{ ResourceGroup = 'rg-seminar-lab'; Role = 'Contributor' })
        }
        @{
            # Day 2, capstone: legal hold and investigation. Its own app, so the case has its own
            # sign-in trail and a Conditional Access policy can limit who uses it.
            DisplayName              = 'Seminar - Legal Hold Case'
            Purpose                  = 'Mailbox legal hold and read-only investigation'
            SignInAudience           = 'AzureADMyOrg'
            PublicClientRedirectUris = @('http://localhost')
            AllowDeviceCode          = $true
            DelegatedPermissions     = @('User.Read', 'eDiscovery.ReadWrite.All', 'AuditLogsQuery-Exchange.Read.All',
                                         'MailboxSettings.Read', 'AuditLog.Read.All')
        }
    )
}
