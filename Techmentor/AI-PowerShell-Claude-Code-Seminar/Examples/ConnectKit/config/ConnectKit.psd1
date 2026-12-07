@{
    # The tenant you are allowed to automate. Use a TEST or LAB tenant in class.
    TenantId          = '00000000-0000-0000-0000-000000000000'
    # Separate az profile per tenant/customer so you never act in the wrong one.
    ProfileName       = 'seminar-lab'
    # Patterns that are refused even if you type the name correctly.
    DenySubscriptions = @('*prod*', '*production*', '*customer*')
    # The only resource group Invoke-LabApi may change (PUT/PATCH/POST/DELETE) in Azure.
    LabResourceGroup  = 'rg-seminar-lab'
    # Graph scopes: read for reports, act only when you need to change something.
    GraphScopes       = @{
        Read = @('User.Read', 'Directory.Read.All', 'AuditLog.Read.All')
        Act  = @('User.Read', 'DeviceManagementManagedDevices.PrivilegedOperations.All')
    }
    # amr values that count as a strong (multi-factor) sign-in.
    MfaMethods        = @('mfa', 'ngcmfa', 'fido', 'rsa')
    # Where the connection log goes. Never tokens, only who/where/when/how.
    LogPath           = '~/.connectkit/logs'
}
