<#
Claude Code PostToolUse hook: parse-checks a PowerShell file right after Claude edits it.
Claude Code sends the tool call as JSON on stdin. Exit code 2 sends stderr back to Claude
so it fixes the problem before moving on. Exit 0 = fine.
#>
$payload = [Console]::In.ReadToEnd() | ConvertFrom-Json
$file = $payload.tool_input.file_path
if (-not $file -or $file -notmatch '\.(ps1|psm1|psd1)$' -or -not (Test-Path $file)) { exit 0 }

$problems = @()
$errors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$errors)
foreach ($e in $errors) { $problems += "PARSE ${file}:$($e.Extent.StartLineNumber) $($e.Message)" }

$text = Get-Content -Path $file -Raw
if ($text -match "[\u201C\u201D\u2018\u2019\u2013]") { $problems += "STYLE ${file}: smart quotes or en-dashes found; use straight quotes and hyphens." }
if ($text -match '"[^"]*\$(?!env:|script:|global:|local:|using:|private:|variable:)[A-Za-z_]\w*:[^:\\]') { $problems += "WARN ${file}: '`$name:' inside a double-quoted string is read as a scope/drive qualifier; use `${name}:" }

if ($problems) {
    [Console]::Error.WriteLine(($problems -join [Environment]::NewLine))
    exit 2
}
exit 0
