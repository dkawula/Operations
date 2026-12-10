foreach ($folder in 'Private', 'Public') {
    $p = Join-Path $PSScriptRoot $folder
    if (Test-Path $p) { Get-ChildItem -Path $p -Filter *.ps1 | ForEach-Object { . $_.FullName } }
}
