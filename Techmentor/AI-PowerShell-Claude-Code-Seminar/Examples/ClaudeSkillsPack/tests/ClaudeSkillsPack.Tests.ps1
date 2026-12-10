BeforeAll {
    $packRoot = Split-Path -Path $PSScriptRoot -Parent
    $skillDirs = Get-ChildItem -Path ([IO.Path]::Combine($packRoot, 'skills')) -Directory
}

Describe 'Claude skills pack' {
    It 'has at least ten skills' {
        $skillDirs.Count | Should -BeGreaterOrEqual 10
    }

    It 'gives every skill a SKILL.md whose name matches its folder and a short description' {
        foreach ($d in $skillDirs) {
            $text = Get-Content -Raw -LiteralPath ([IO.Path]::Combine($d.FullName, 'SKILL.md'))
            $text | Should -Match '(?s)^---\s*\r?\nname:\s*(\S+).*?\r?\ndescription:\s*(.+?)\r?\n---'
            $null = $text -match '(?m)^name:\s*(\S+)'
            $Matches[1] | Should -Be $d.Name -Because "folder $($d.Name)"
            $d.Name | Should -Match '^[a-z0-9-]{1,64}$'
            $null = $text -match '(?m)^description:\s*(.+)$'
            $Matches[1].Length | Should -BeLessOrEqual 1024
            $text | Should -Match 'What I want Claude Code to do'
        }
    }

    It 'ships a valid settings.json that denies deletes and peering' {
        $json = Get-Content -Raw -LiteralPath ([IO.Path]::Combine($packRoot, 'settings', 'settings.json')) | ConvertFrom-Json
        ($json.permissions.deny -join ' ') | Should -Match 'az group delete'
        ($json.permissions.deny -join ' ') | Should -Match 'vnet peering'
    }

    It 'contains no real email addresses, GUIDs or tokens' {
        $files = Get-ChildItem -Path $packRoot -Recurse -File -Include *.md, *.json, *.ps1 |
            Where-Object { $_.FullName -notmatch '[\\/]tests[\\/]' }
        $hits = $files | Select-String -Pattern '[\w.+-]+@(?!contoso\.example|lab\.example)[\w-]+\.[\w.]+', '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[1-9a-f][0-9a-f]{11}', 'eyJ[A-Za-z0-9_-]{10,}'
        $hits | Should -BeNullOrEmpty
    }

    It 'installer writes nothing under -WhatIf' {
        $fakeHome = Join-Path ([IO.Path]::GetTempPath()) ("skills-" + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $fakeHome | Out-Null
        try {
            & ([IO.Path]::Combine($packRoot, 'Install-ClaudeSkillsPack.ps1')) -Scope Project -ProjectPath $fakeHome -IncludeClaudeMd -IncludeSettings -WhatIf 6>$null
            @(Get-ChildItem -Path $fakeHome -Recurse -Force).Count | Should -Be 0
        } finally { Remove-Item -LiteralPath $fakeHome -Recurse -Force }
    }

    It 'installer copies every skill into a project and skips existing files' {
        $fakeHome = Join-Path ([IO.Path]::GetTempPath()) ("skills-" + [guid]::NewGuid())
        New-Item -ItemType Directory -Path $fakeHome | Out-Null
        try {
            & ([IO.Path]::Combine($packRoot, 'Install-ClaudeSkillsPack.ps1')) -Scope Project -ProjectPath $fakeHome -IncludeClaudeMd 6>$null
            @(Get-ChildItem -Path ([IO.Path]::Combine($fakeHome, '.claude', 'skills')) -Directory).Count | Should -Be $skillDirs.Count
            Test-Path ([IO.Path]::Combine($fakeHome, 'CLAUDE.md')) | Should -BeTrue
            Set-Content -LiteralPath ([IO.Path]::Combine($fakeHome, 'CLAUDE.md')) -Value 'mine'
            & ([IO.Path]::Combine($packRoot, 'Install-ClaudeSkillsPack.ps1')) -Scope Project -ProjectPath $fakeHome -IncludeClaudeMd 6>$null 3>$null
            (Get-Content -Raw ([IO.Path]::Combine($fakeHome, 'CLAUDE.md'))).Trim() | Should -Be 'mine'
        } finally { Remove-Item -LiteralPath $fakeHome -Recurse -Force }
    }
}
