BeforeAll {
    $kit = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $kit 'ScriptReview/ScriptReview.psd1') -Force
    $sample = Join-Path $kit 'samples/Legacy-Sample.ps1'
}

Describe 'Invoke-ScriptReview' {
    BeforeAll {
        Copy-Item $sample (Join-Path $TestDrive 'old.ps1')
        $f = Invoke-ScriptReview -Path (Join-Path $TestDrive 'old.ps1') -SkipPSScriptAnalyzer
    }
    It 'finds the plain-text password as an Error on line 8' {
        $hit = $f | Where-Object Rule -eq 'SR002'
        $hit.Severity | Should -Be 'Error'
        $hit.Line | Should -Be 8
    }
    It 'finds every alias: gwmi, gc, ?, select, ft' {
        ($f | Where-Object Rule -eq 'SR001').Message | Should -HaveCount 5
    }
    It 'flags Get-WmiObject (via gwmi) as legacy' {
        $f | Where-Object { $_.Rule -eq 'SR008' -and $_.Line -eq 4 } | Should -Not -BeNullOrEmpty
    }
    It 'flags += inside the loop, the empty catch, Write-Host and Invoke-Expression' {
        $f.Rule | Should -Contain 'SR007'
        $f.Rule | Should -Contain 'SR004'
        $f.Rule | Should -Contain 'SR003'
        $f.Rule | Should -Contain 'SR005'
    }
    It 'flags the function name, missing CmdletBinding, smart quotes, trailing space and hard-coded paths' {
        foreach ($r in 'SR006', 'SR010', 'SR011', 'SR009', 'SR012') { $f.Rule | Should -Contain $r }
    }
    It 'sorts Errors first' {
        $f[0].Severity | Should -Be 'Error'
    }
    It 'reports a clean script as clean' {
        Set-Content -Path (Join-Path $TestDrive 'clean.ps1') -Value @(
            'function Get-Thing {', '    [CmdletBinding()]', '    param([string]$Name)', '    Get-ChildItem -Path $Name', '}')
        Invoke-ScriptReview -Path (Join-Path $TestDrive 'clean.ps1') -SkipPSScriptAnalyzer | Should -BeNullOrEmpty
    }
    It 'throws on a missing file' {
        { Invoke-ScriptReview -Path (Join-Path $TestDrive 'nope.ps1') } | Should -Throw '*not found*'
    }
}

Describe 'Export-ScriptReviewReport' {
    It 'writes a Markdown report with a summary, the findings and fix-by-hand guidance' {
        Copy-Item $sample (Join-Path $TestDrive 'old.ps1')
        $out = Join-Path $TestDrive 'reports/old.review.md'
        $null = Invoke-ScriptReview -Path (Join-Path $TestDrive 'old.ps1') -SkipPSScriptAnalyzer | Export-ScriptReviewReport -OutFile $out
        $md = Get-Content -Raw $out
        $md | Should -Match '## Summary'
        $md | Should -Match '\| Error \| 2 \|'
        $md | Should -Match '## How to fix each one by hand'
        $md | Should -Match 'Get-Secret'
    }
    It 'writes nothing under -WhatIf' {
        $out = Join-Path $TestDrive 'whatif.md'
        Invoke-ScriptReview -Path $sample -SkipPSScriptAnalyzer | Export-ScriptReviewReport -OutFile $out -WhatIf
        Test-Path $out | Should -BeFalse
    }
}

Describe 'Repair-ScriptReviewFinding' {
    BeforeEach {
        $old = Join-Path $TestDrive 'old.ps1'
        Copy-Item $sample $old -Force
        $before = (Get-FileHash $old).Hash
    }
    It 'writes a fixed COPY and never changes the original' {
        $r = Repair-ScriptReviewFinding -Path $old
        $r.Written | Should -BeTrue
        (Get-FileHash $old).Hash | Should -Be $before
        Test-Path (Join-Path $TestDrive 'old.fixed.ps1') | Should -BeTrue
    }
    It 'expands aliases, straightens quotes and trims trailing space' {
        $r = Repair-ScriptReviewFinding -Path $old
        $fixed = Get-Content -Raw $r.FixedPath
        $fixed | Should -Match 'Get-WmiObject Win32_LogicalDisk'
        $fixed | Should -Match 'Where-Object \{'
        $fixed | Should -Match 'Select-Object DeviceID'
        $fixed | Should -Match 'Write-Host "Done"'
        $fixed | Should -Not -Match '[ \t]+\r?\n'
        ($r.Fixes | Where-Object Rule -eq 'SR001') | Should -HaveCount 5
    }
    It 'leaves the by-hand problems alone (the password is still there for a human to remove)' {
        $r = Repair-ScriptReviewFinding -Path $old
        Get-Content -Raw $r.FixedPath | Should -Match 'Summer2019!'
    }
    It 'refuses to overwrite the original' {
        { Repair-ScriptReviewFinding -Path $old -OutFile $old } | Should -Throw '*never overwritten*'
    }
    It 'writes nothing under -WhatIf' {
        $r = Repair-ScriptReviewFinding -Path $old -OutFile (Join-Path $TestDrive 'wi.ps1') -WhatIf
        $r.Written | Should -BeFalse
        Test-Path (Join-Path $TestDrive 'wi.ps1') | Should -BeFalse
    }
    It 'the fixed copy has no auto-fixable findings left' {
        $r = Repair-ScriptReviewFinding -Path $old
        Invoke-ScriptReview -Path $r.FixedPath -SkipPSScriptAnalyzer | Where-Object AutoFix | Should -BeNullOrEmpty
    }
}

Describe 'Compare-ScriptVersion' {
    BeforeAll {
        $a = Join-Path $TestDrive 'a.ps1'; $b = Join-Path $TestDrive 'b.ps1'
        Set-Content $a -Value @('one', 'two', 'three', 'four')
        Set-Content $b -Value @('one', 'TWO', 'three', 'four', 'five')
    }
    It 'pairs lines side by side and marks changed and added lines' {
        $rows = Compare-ScriptVersion $a $b
        ($rows | Where-Object Change -eq 'Same') | Should -HaveCount 3
        $chg = $rows | Where-Object Change -eq 'Changed'
        $chg.Left | Should -Be 'two'
        $chg.Right | Should -Be 'TWO'
        ($rows | Where-Object Change -eq 'Added').Right | Should -Be 'five'
    }
    It '-ChangedOnly returns only the differences' {
        Compare-ScriptVersion $a $b -ChangedOnly | Should -HaveCount 2
    }
    It 'writes an HTML page with both versions, HTML-encoded' {
        Set-Content $b -Value @('one', '<b>two</b>', 'three', 'four')
        $html = Join-Path $TestDrive 'cmp.html'
        $null = Compare-ScriptVersion $a $b -OutFile $html
        $page = Get-Content -Raw $html
        $page | Should -Match '&lt;b&gt;two&lt;/b&gt;'
        $page | Should -Match 'class="chg"'
    }
}

Describe 'Audit trail' {
    BeforeEach {
        $logs = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        $log = Set-ScriptReviewAudit -LogPath $logs
        Copy-Item $sample (Join-Path $TestDrive 'old.ps1') -Force
    }
    AfterEach { Set-ScriptReviewAudit -Disable }

    It 'records review, repair and compare with who, where and the file hash' {
        $old = Join-Path $TestDrive 'old.ps1'
        $null = Invoke-ScriptReview -Path $old -SkipPSScriptAnalyzer
        $r = Repair-ScriptReviewFinding -Path $old
        $null = Compare-ScriptVersion $old $r.FixedPath -OutFile (Join-Path $TestDrive 'c.html')
        $recs = Get-Content $log | ForEach-Object { $_ | ConvertFrom-Json }
        $recs.action | Should -Be @('AuditStart', 'Review', 'Repair', 'Compare')
        $recs[1].sha256 | Should -Match '^[0-9a-f]{64}$'
        $recs[1].computer | Should -Not -BeNullOrEmpty
        $recs[2].data.fixes | Should -BeGreaterThan 0
    }
    It 'logs a -WhatIf repair as WhatIf, so dry runs leave a trail too' {
        $null = Repair-ScriptReviewFinding -Path (Join-Path $TestDrive 'old.ps1') -WhatIf
        ((Get-Content $log)[-1] | ConvertFrom-Json).result | Should -Be 'WhatIf'
    }
    It 'never writes a secret-looking key' {
        Write-ScriptReviewAudit -Action 'Test' -Data @{ clientSecret = 'abc123'; note = 'ok' }
        Get-Content -Raw $log | Should -Not -Match 'abc123'
        Get-Content -Raw $log | Should -Match '"note":"ok"'
    }
    It 'says an untouched log is valid, however many records (no false alarms)' {
        1..30 | ForEach-Object { Write-ScriptReviewAudit -Action 'Test' -Data @{ n = $_ } }
        (Test-ScriptReviewAuditLog -Path $log).Valid | Should -BeTrue
    }
    It 'detects a tampered log line' {
        $null = Invoke-ScriptReview -Path (Join-Path $TestDrive 'old.ps1') -SkipPSScriptAnalyzer
        (Test-ScriptReviewAuditLog -Path $log).Valid | Should -BeTrue
        $lines = Get-Content $log
        $lines[1] = $lines[1] -replace '"result":"Success"', '"result":"Failure"'
        Set-Content $log -Value $lines
        $t = Test-ScriptReviewAuditLog -Path $log
        $t.Valid | Should -BeFalse
        $t.BrokenAt | Should -Be 2
    }
}

Describe 'Rules catalogue' {
    It 'has 12 rules, each with guidance' {
        $rules = Get-ScriptReviewRule
        $rules | Should -HaveCount 12
        $rules | Where-Object { -not $_.Guidance } | Should -BeNullOrEmpty
    }
}
