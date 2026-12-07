foreach ($folder in 'Private', 'Public') {
    $path = Join-Path $PSScriptRoot $folder
    if (Test-Path $path) { Get-ChildItem $path -Filter *.ps1 | ForEach-Object { . $_.FullName } }
}
