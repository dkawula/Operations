@{
    ResourceGroup    = 'rg-seminar-lab'       # must start rg- and contain 'lab'. Created by the kit, never an existing group
    Location         = 'canadacentral'
    Owner            = 'your-name'                # goes in a tag so the bill has a name on it
    ExpiresInDays    = 2                          # tag only: a reminder for you and your cleanup script
    # The lab's OWN network, in the lab's resource group. Private range, never peered to anything.
    VnetName         = 'vnet-seminar-lab'
    VnetPrefix       = '10.250.0.0/16'
    SubnetName       = 'snet-lab'
    SubnetPrefix     = '10.250.1.0/24'

    VmName           = 'lab-srv01'
    VmSize           = 'Standard_B2s'
    Image            = 'MicrosoftWindowsServer:WindowsServer:2025-datacenter-azure-edition:latest'
    AdminUser        = 'labadmin'                 # password is asked for at deploy time, never stored
    AutoShutdownUtc  = '0300'                     # 03:00 UTC every day

    # Subscriptions you must never deploy a lab into. Wildcards allowed. Checked by name AND id.
    DenySubscriptions = @('*prod*', '*production*', '*customer*')
}
