# Copied verbatim from Invoke-KqlHunt.ps1 (Operations repo @682693f) so the parity test compares the real original.
function Test-Expect {
    param([int]$Rows, [string]$Expect, [bool]$Ran)
    if (-not $Ran) { return 'FAIL' }
    switch -Regex ($Expect) {
        '(?i)^rows?$'        { if ($Rows -gt 0) { 'PASS' } else { 'EMPTY' }; break }
        '(?i)^(empty|none)$' { if ($Rows -eq 0) { 'PASS' } else { 'FAIL' }; break }
        '^>=\s*(\d+)$'       { if ($Rows -ge [int]$Matches[1]) { 'PASS' } else { 'FAIL' }; break }
        '^>\s*(\d+)$'        { if ($Rows -gt [int]$Matches[1]) { 'PASS' } else { 'FAIL' }; break }
        '^<\s*(\d+)$'        { if ($Rows -lt [int]$Matches[1]) { 'PASS' } else { 'FAIL' }; break }
        '^==?\s*(\d+)$'      { if ($Rows -eq [int]$Matches[1]) { 'PASS' } else { 'FAIL' }; break }
        default              { if ($Rows -gt 0) { 'PASS' } else { 'EMPTY' } }
    }
}
