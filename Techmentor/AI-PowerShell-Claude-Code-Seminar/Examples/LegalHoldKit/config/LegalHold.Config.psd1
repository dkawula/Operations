# Every value that changes per tenant or per case lives here. No IDs are committed: fill them in locally.
@{
    TenantId          = ''                                  # your TEST tenant ID
    ClientId          = ''                                  # client ID of 'Seminar - Legal Hold Case' (Lab 4)
    # Least privilege for this case. Each one is explained in the README.
    Scopes            = @('User.Read', 'eDiscovery.ReadWrite.All', 'AuditLogsQuery-Exchange.Read.All',
                          'MailboxSettings.Read', 'AuditLog.Read.All')
    InternalDomains   = @('contoso.example')               # mail to anything else counts as external
    HoldMethod        = 'Litigation'                        # Litigation | eDiscovery | Both
    LitigationHoldDuration = 'Unlimited'                    # or a number of days
    LookbackDays      = 30
    AuditOperations   = @('MailItemsAccessed', 'New-InboxRule', 'Set-InboxRule', 'UpdateInboxRules',
                          'HardDelete', 'SoftDelete', 'MoveToDeletedItems', 'Add-MailboxPermission',
                          'Add-RecipientPermission', 'Set-Mailbox')
    AuditPollSeconds  = 30
    AuditMaxPolls     = 20
    DeleteThreshold   = 50                                  # more deletions than this in the window is flagged
    LogPath           = './logs'
    CasePath          = './cases'
}
