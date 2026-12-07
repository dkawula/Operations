# App registrations as code. One entry per app. Permission NAMES, not GUIDs.
@{
    Apps = @(
        @{
            DisplayName          = 'Workshop Web App'
            SignInAudience       = 'AzureADMyOrg'          # single tenant
            WebRedirectUris      = @('https://localhost:5001/signin-oidc')
            DelegatedPermissions = @('User.Read')
        }
        @{
            DisplayName            = 'Workshop Daemon'
            SignInAudience         = 'AzureADMyOrg'
            ApplicationPermissions = @('User.Read.All')    # needs admin consent
            CreateCertificate      = $true                 # no client secrets, ever
            CertificateMonths      = 6
        }
    )
}
