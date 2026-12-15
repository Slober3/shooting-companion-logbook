# Rebuild the license bundle shown in Settings from checked-in license texts.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/..").Path
$base = Join-Path $root 'third_party/licenses/OpenCV-4.14.0'
$files = @(Get-Item -LiteralPath (Join-Path $root 'LICENSE')) + @(Get-ChildItem -LiteralPath $base -File -Recurse | Sort-Object Name)
$all = foreach ($file in $files) {
    $label = if ($file.DirectoryName -eq $root) { 'Shooting Companion' } else { 'OpenCV 4.14.0' }
    "$label / $($file.Name)"
    ''
    [IO.File]::ReadAllText($file.FullName).TrimEnd()
    ''
}
$assets = Join-Path $root 'apps/mobile/assets'
[IO.Directory]::CreateDirectory($assets) | Out-Null
$text = (($all -join "`n") -replace "`r`n", "`n") -replace '[ \t]+(?=\n)', ''
[IO.File]::WriteAllText((Join-Path $assets 'native-notices.txt'),$text,[Text.UTF8Encoding]::new($false))
