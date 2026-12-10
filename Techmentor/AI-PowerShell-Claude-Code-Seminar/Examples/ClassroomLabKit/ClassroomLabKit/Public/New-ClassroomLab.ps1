function New-ClassroomLab {
    <#
    .SYNOPSIS
        Builds the classroom: per lab its own resource group and VNet, a Windows Server 2025 domain controller
        (claude.lab) and a domain-joined Windows 11 jumpbox with Claude Code and the seminar repos. No auto-shutdown.
    .DESCRIPTION
        Gates first, once: deny-listed subscription, typed subscription name, the lab password (asked twice, never
        stored or printed), your public IP, the Windows 11 image, vCPU quota. Then the labs build in parallel
        (PowerShell 7), about 40 minutes. Running it again finishes or repairs a lab: every step checks first.
    .EXAMPLE
        New-ClassroomLab -ConfigPath .\config\ClassroomLab.psd1 -WhatIf
    .EXAMPLE
        New-ClassroomLab -ConfigPath .\config\ClassroomLab.psd1 -Lab lab00
    .EXAMPLE
        New-ClassroomLab -ConfigPath .\config\ClassroomLab.psd1
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string]$ConfigPath,
        [string[]]$Lab,
        [securestring]$AdminPassword,
        [string]$TypedSubscriptionName,
        [ValidateRange(1, 10)] [int]$ThrottleLimit = 6,
        [int]$RebootWaitSeconds = 180
    )
    $cfg = Import-ClassroomLabConfig -Path $ConfigPath
    $labs = @($cfg.Labs | Where-Object { -not $Lab -or $_.Name -in $Lab })
    if (-not $labs) { throw "No lab in the config matches '$($Lab -join ', ')'." }

    $ctx = Get-ClassroomLabContext
    $null = Assert-ClassroomLabTarget -Context $ctx -DenyList $cfg.DenySubscriptions -TypedName $TypedSubscriptionName -SkipTypedName:$WhatIfPreference

    if (-not $AdminPassword) {
        if ($WhatIfPreference) { $AdminPassword = ConvertTo-SecureString 'WhatIf-Only-Not-Used-1!' -AsPlainText -Force }
        else {
            $AdminPassword = Read-Host -AsSecureString -Prompt "Lab password for $($cfg.NetbiosName.ToLower())\$($cfg.AdminUser) and .\$($cfg.AdminUser)"
            $again = Read-Host -AsSecureString -Prompt 'Type it again'
            $a = [System.Net.NetworkCredential]::new('', $AdminPassword).Password
            $b = [System.Net.NetworkCredential]::new('', $again).Password
            $same = $a -ceq $b
            $a = $b = $null
            if (-not $same) { throw 'The two passwords do not match. Nothing was created.' }
        }
    }
    $pw = [System.Net.NetworkCredential]::new('', $AdminPassword).Password
    $classes = @('[A-Z]', '[a-z]', '\d', '[^A-Za-z0-9]' | Where-Object { $pw -cmatch $_ }).Count
    $long = $pw.Length -ge 12
    $pw = $null
    if (-not $long -or $classes -lt 3) { throw 'Azure needs a password of 12+ characters with 3 of: upper, lower, digit, symbol.' }

    $ips = @($cfg.InstructorIps | Where-Object { $_ })
    if (-not $ips) { $ips = @(Get-MyPublicIp) }
    Write-Information "RDP will be open to the instructor at $($ips -join ', ') on every lab." -InformationAction Continue

    $image = $cfg.JumpImage
    if ($image -eq 'auto') {
        $skus = @(Invoke-AzCli -Arguments @('vm', 'image', 'list-skus', '--location', $cfg.Location, '--publisher', 'MicrosoftWindowsDesktop', '--offer', 'windows-11') |
            ForEach-Object { $_.name } | Where-Object { $_ -match '^win11-(\d{2})h(\d)-pro$' } |
            Sort-Object { [int]($_ -replace '^win11-(\d{2})h(\d)-pro$', '$1$2') } -Descending)
        $sku = if ($skus) { $skus[0] } else { 'win11-24h2-pro' }
        $image = "MicrosoftWindowsDesktop:windows-11:${sku}:latest"
    }
    Write-Information "Jumpbox image: $image" -InformationAction Continue

    $need = $labs.Count * ([int]($cfg.DcSize -replace '^Standard_[A-Za-z]+(\d+).*$', '$1') + [int]($cfg.JumpSize -replace '^Standard_[A-Za-z]+(\d+).*$', '$1'))
    try {
        $cores = Invoke-AzCli -Arguments @('vm', 'list-usage', '--location', $cfg.Location) | Where-Object { $_.name.value -eq 'cores' }
        if ($cores -and ([int]$cores.limit - [int]$cores.currentValue) -lt $need) {
            Write-Warning "These labs need $need vCPUs but $($cfg.Location) has $([int]$cores.limit - [int]$cores.currentValue) free (limit $($cores.limit)). Ask for more quota, or use smaller sizes (JumpSize = 'Standard_D2s_v5') in the config."
        }
    }
    catch { Write-Warning "Could not read vCPU quota: $($_.Exception.Message)" }

    $logDir = Join-Path (Split-Path (Resolve-Path $ConfigPath) -Parent | Split-Path -Parent) 'logs'
    New-Item -ItemType Directory -Path $logDir -Force -WhatIf:$false | Out-Null

    if ($WhatIfPreference -or $ThrottleLimit -le 1 -or $labs.Count -eq 1) {
        foreach ($l in $labs) {
            Build-ClassroomLabInstance -Config $cfg -Lab $l -InstructorIps $ips -Password $AdminPassword -JumpImage $image -LogFolder $logDir -RebootWaitSeconds $RebootWaitSeconds
        }
        return
    }
    Write-Information "Building $($labs.Count) labs in parallel. Each writes logs\<lab>.log. About 40 minutes." -InformationAction Continue
    $manifest = Join-Path $PSScriptRoot '..\ClassroomLabKit.psd1'
    $labs | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
        $m = Import-Module $using:manifest -Force -PassThru
        & $m { param($c, $l, $i, $p, $img, $log, $w) Build-ClassroomLabInstance -Config $c -Lab $l -InstructorIps $i -Password $p -JumpImage $img -LogFolder $log -RebootWaitSeconds $w } `
            $using:cfg $_ $using:ips $using:AdminPassword $using:image $using:logDir $using:RebootWaitSeconds
    }
}
