param([string]$Destination = (Join-Path $PSScriptRoot '..\.tooling\opencv-4.14.0'))
$ErrorActionPreference = 'Stop'
$version = '4.14.0'
$expectedSha256 = 'e8cfaf2e51f2e2127a6ede91718d1ef7587f8b6e62db922816e7c33a1f1116a7'
$resolvedDestination = [IO.Path]::GetFullPath($Destination)
$sdkMarker = Join-Path $resolvedDestination 'OpenCV-android-sdk\sdk\native\jni\OpenCVConfig.cmake'
if (Test-Path -LiteralPath $sdkMarker) {
    Write-Output (Join-Path $resolvedDestination 'OpenCV-android-sdk')
    exit 0
}
if (Test-Path -LiteralPath $resolvedDestination) {
    throw "Destination already exists without a valid SDK: $resolvedDestination. Choose an empty destination."
}
$temporaryBase = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$temporaryRoot = Join-Path $temporaryBase ('sc-next-opencv-' + [Guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path $temporaryRoot | Out-Null
    $archivePath = Join-Path $temporaryRoot 'sdk.zip'
    Invoke-WebRequest "https://github.com/opencv/opencv/releases/download/$version/opencv-$version-android-sdk.zip" -OutFile $archivePath
    if ((Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expectedSha256) { throw 'OpenCV checksum mismatch.' }
    $extractPath = Join-Path $temporaryRoot 'extract'
    Expand-Archive -LiteralPath $archivePath -DestinationPath $extractPath
    if (-not (Test-Path -LiteralPath (Join-Path $extractPath 'OpenCV-android-sdk\sdk\native\jni\OpenCVConfig.cmake'))) { throw 'Unexpected SDK layout.' }
    New-Item -ItemType Directory -Path (Split-Path -Parent $resolvedDestination) -Force | Out-Null
    # A new destination only. Never delete or replace a user's existing directory.
    Copy-Item -LiteralPath $extractPath -Destination $resolvedDestination -Recurse
    Write-Output (Join-Path $resolvedDestination 'OpenCV-android-sdk')
} finally {
    $checked = [IO.Path]::GetFullPath($temporaryRoot)
    if (-not $checked.StartsWith($temporaryBase.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe temporary path.' }
    if ((Split-Path -Leaf $checked) -notmatch '^sc-next-opencv-[0-9a-f]{32}$') { throw 'Unexpected temporary folder.' }
    if (Test-Path -LiteralPath $checked) { Remove-Item -LiteralPath $checked -Recurse -Force }
}
