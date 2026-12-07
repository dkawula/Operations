#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Ring 1: integration tests. No mocks: real files on a real (throwaway) Windows.
# Designed to run inside Windows Sandbox via tests\Run-InSandbox.ps1, but safe anywhere.

BeforeAll {
    $repoRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module (Join-Path $repoRoot 'DemoLabKit\DemoLabKit.psd1') -Force
    $script:cfg  = Import-LabConfig -Path (Join-Path $repoRoot 'config\LabConfig.psd1')
    $script:work = Join-Path ([IO.Path]::GetTempPath()) ('DemoLabKit-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $script:cred = [pscredential]::new('Administrator', (ConvertTo-SecureString 'Workshop-Only-123!' -AsPlainText -Force))
}

AfterAll {
    if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
}

Describe 'Building the lab working folders from config' {
    It 'creates WorkingDir subfolders for every VM' {
        foreach ($vm in $cfg.VMs) {
            Confirm-LabPath -Path (Join-Path $work $vm.Name) | Out-Null
        }
        (Get-ChildItem $work -Directory).Count | Should -Be $cfg.VMs.Count
    }
}

Describe 'Unattend files for every VM in the config' {
    It 'writes a valid unattend.xml per VM' {
        foreach ($vm in $cfg.VMs) {
            $path = Join-Path $work "$($vm.Name)\unattend.xml"
            New-LabUnattendFile -Path $path -ComputerName $vm.Name -Organization $cfg.Lab.Organization `
                -Owner $cfg.Lab.Owner -TimeZone $cfg.Lab.TimeZone -AdminCredential $cred | Out-Null
            { [xml](Get-Content $path -Raw) } | Should -Not -Throw
        }
    }
    It 'gives every VM its own computer name' {
        foreach ($vm in $cfg.VMs) {
            (Get-Content (Join-Path $work "$($vm.Name)\unattend.xml") -Raw) | Should -Match "<ComputerName>$($vm.Name)</ComputerName>"
        }
    }
    It 'logs to a file when DEMOLABKIT_LOG is set' {
        $log = Join-Path $work 'lab.log'
        $env:DEMOLABKIT_LOG = $log
        try { Write-LabLog -SystemName 'TEST' -Message 'hello' 6>$null } finally { Remove-Item Env:\DEMOLABKIT_LOG }
        (Get-Content $log) | Should -Match '\[TEST\]::hello'
    }
}
