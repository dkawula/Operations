<#
.SYNOPSIS
    Copies the seminar's Claude Code skills (and optionally CLAUDE.md and settings) into place.
.DESCRIPTION
    -Scope User    : skills go to ~/.claude/skills (every project on this machine).
    -Scope Project : skills go to <ProjectPath>/.claude/skills (one repo, shared through Git).
    Existing files are never overwritten unless you add -Force. Run with -WhatIf first.
.EXAMPLE
    ./Install-ClaudeSkillsPack.ps1 -Scope User -WhatIf
.EXAMPLE
    ./Install-ClaudeSkillsPack.ps1 -Scope Project -ProjectPath $HOME/Seminar/MyScripts -IncludeClaudeMd -IncludeSettings
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('User', 'Project')]
    [string]$Scope = 'User',
    [string]$ProjectPath = (Get-Location).Path,
    [switch]$IncludeClaudeMd,
    [switch]$IncludeSettings,
    [switch]$Force
)

$source = $PSScriptRoot
$root = if ($Scope -eq 'User') { [IO.Path]::Combine($HOME, '.claude') } else { [IO.Path]::Combine($ProjectPath, '.claude') }

$copies = [System.Collections.Generic.List[object]]::new()
foreach ($skill in Get-ChildItem -Path ([IO.Path]::Combine($source, 'skills')) -Directory) {
    $copies.Add([pscustomobject]@{
        From = [IO.Path]::Combine($skill.FullName, 'SKILL.md')
        To   = [IO.Path]::Combine($root, 'skills', $skill.Name, 'SKILL.md')
    })
}
if ($IncludeClaudeMd) {
    $target = if ($Scope -eq 'User') { [IO.Path]::Combine($root, 'CLAUDE.md') } else { [IO.Path]::Combine($ProjectPath, 'CLAUDE.md') }
    $copies.Add([pscustomobject]@{ From = [IO.Path]::Combine($source, 'CLAUDE.md'); To = $target })
}
if ($IncludeSettings) {
    $copies.Add([pscustomobject]@{
        From = [IO.Path]::Combine($source, 'settings', 'settings.json')
        To   = [IO.Path]::Combine($root, 'settings.json')
    })
}

foreach ($c in $copies) {
    if ((Test-Path -LiteralPath $c.To) -and -not $Force) {
        Write-Warning "Skipped $($c.To): it already exists. Merge it by hand, or use -Force."
        continue
    }
    if ($PSCmdlet.ShouldProcess($c.To, 'Copy seminar file')) {
        $dir = Split-Path -Path $c.To -Parent
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Copy-Item -LiteralPath $c.From -Destination $c.To -Force
        Write-Host "Copied $($c.To)"
    }
}
Write-Host "Done. Start a new Claude Code session and ask: 'Which skills do you have?'"
