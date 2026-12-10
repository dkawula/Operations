@{
    # Six labs: lab00 is the instructor's, lab01-lab05 are the students'. Each lab gets its OWN resource group
    # (rg-claudelab-labNN) and its OWN VNet (10.1NN.0.0/16), never peered to anything.
    Prefix          = 'claudelab'
    Location        = 'canadacentral'
    Owner           = 'instructor'                # goes in a tag so the bill has a name on it
    Labs            = @(
        @{ Name = 'lab00'; Student = 'Instructor'; StudentIp = '' }
        @{ Name = 'lab01'; Student = 'Student 1'; StudentIp = '' }    # StudentIp: their public IPv4, or add it later
        @{ Name = 'lab02'; Student = 'Student 2'; StudentIp = '' }    # with Add-ClassroomLabAccess
        @{ Name = 'lab03'; Student = 'Student 3'; StudentIp = '' }
        @{ Name = 'lab04'; Student = 'Student 4'; StudentIp = '' }
        @{ Name = 'lab05'; Student = 'Student 5'; StudentIp = '' }
    )
    InstructorIps   = @()                         # empty = your current public IP, found at build time

    DomainName      = 'claude.lab'
    NetbiosName     = 'CLAUDE'
    AdminUser       = 'labadmin'                  # claude\labadmin AND .\labadmin. Password asked at build time, never stored

    DcSize          = 'Standard_B2ms'             # 2 vCPU: Windows Server 2025 domain controller, no public IP
    DcImage         = 'MicrosoftWindowsServer:WindowsServer:2025-datacenter-azure-edition:latest'
    DcLicenseType   = 'Windows_Server'            # Azure Hybrid Benefit: bring your own Windows Server licence (no Windows charge)
    JumpSize        = 'Standard_D4s_v5'           # 4 vCPU: Windows 11 jumpbox, where the students work
    JumpImage       = 'auto'                      # auto = newest win11-*-pro image in the region
    JumpLicenseType = 'Windows_Client'            # Hybrid / multi-tenant hosting rights for Windows 11 (M365 / Windows E3/E5)

    # Cloned into $HOME\Seminar on every jumpbox: Name|URL|commit (blank commit = default branch)
    Repos           = @(
        'Hyper-V|https://github.com/dkawula/Hyper-V.git|3a87860'
        'Operations|https://github.com/dkawula/Operations.git|682693f'
        'Kit|https://github.com/dkawula/AI-PowerShell-Claude-Code-Seminar.git|'
    )

    # Subscriptions a lab must never be built in. Wildcards; checked against name AND id. Add your customers here.
    DenySubscriptions = @('*prod*', '*production*', '*customer*')
}
