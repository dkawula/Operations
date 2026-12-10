foreach ($folder in 'Private', 'Public') {
    $path = Join-Path -Path $PSScriptRoot -ChildPath $folder
    if (Test-Path -Path $path) {
        Get-ChildItem -Path $path -Filter '*.ps1' | ForEach-Object { . $_.FullName }
    }
}
$script:GuestFolder = Join-Path (Split-Path $PSScriptRoot -Parent) 'guest'
