param(
    [Parameter(Mandatory)][string]$Apk,
    [string]$BuildTools = "$env:ANDROID_HOME/build-tools/36.0.0",
    [string]$Llvm = "$env:ANDROID_HOME/ndk/28.2.13676358/toolchains/llvm/prebuilt/windows-x86_64/bin",
    [string]$ExpectedVersion = '0.2.0',
    [string]$ExpectedCertificate
)
$ErrorActionPreference = 'Stop'
$absolute = (Resolve-Path -LiteralPath $Apk).Path
$sign = & "$BuildTools/apksigner.bat" verify --verbose --print-certs $absolute
if ($LASTEXITCODE -or !($sign -match 'scheme v[23].*: true')) { throw 'APK-handtekening ontbreekt of is ongeldig.' }
$sign | Where-Object { $_ -match 'certificate SHA-256 digest|scheme v[23].*true' }
if ($ExpectedCertificate -and !($sign -match ('SHA-256 digest: ' + ($ExpectedCertificate -replace ':','') + '$'))) {
    throw 'Het ondertekeningscertificaat is gewijzigd.'
}
$badge = & "$BuildTools/aapt.exe" dump badging $absolute
if ($LASTEXITCODE -or !($badge -match "^package: name='app\.shootingcompanion\.logbook'") -or
    !($badge -match ("versionName='" + [regex]::Escape($ExpectedVersion) + "'")) -or
    !($badge -match "^sdkVersion:'33'") -or !($badge -match "^native-code: 'arm64-v8a'\s*$")) {
    throw 'Controleer app-ID, versie, Android 13 en ARM64.'
}
$badge | Where-Object { $_ -match '^(package:|sdkVersion|targetSdkVersion|native-code|uses-permission)' }
$permissions = & "$BuildTools/aapt.exe" dump permissions $absolute
if ($LASTEXITCODE -or !($permissions -match 'android\.permission\.CAMERA') -or $permissions -match 'android\.permission\.(INTERNET|ACCESS_NETWORK_STATE|RECORD_AUDIO|MANAGE_EXTERNAL_STORAGE|READ_EXTERNAL_STORAGE|READ_MEDIA|WRITE_EXTERNAL_STORAGE)') {
    throw 'Onverwachte netwerk- of bestandstoegang.'
}
$manifest = & "$BuildTools/aapt.exe" dump xmltree $absolute AndroidManifest.xml
if ($LASTEXITCODE -or !($manifest -match 'android:allowBackup.*0x0$') -or
    !($manifest -match 'android:dataExtractionRules') -or ($manifest -match 'android:debuggable.*0xffffffff')) {
    throw 'Controleer manifest en automatische back-up.'
}
& "$BuildTools/zipalign.exe" -c -P 16 4 $absolute
if ($LASTEXITCODE) {throw "ZIP-uitlijning is niet geschikt voor pagina's van 16 KiB."}
$archive = [IO.Compression.ZipFile]::OpenRead($absolute)
$needed = @('libapp.so','libflutter.so','libshooting_companion_vision.so')
try {
    if (!$archive.GetEntry('assets/flutter_assets/assets/native-notices.txt')) {throw 'Licenties ontbreken.'}
    if ($archive.Entries.FullName -match '\.(?:sclog|sqlite|scbackup|db|heic|jpe?g|p12|jks|keystore)$') {
        throw 'Controleer onverwachte originele media of privébestanden in de APK.'
    }
    $paths = @($env:USERPROFILE,$env:USERPROFILE.Replace('\','/'))
    foreach ($entry in $archive.Entries.Where({$_.FullName -match '^lib/.+\.so$'})) {
        if ($entry.FullName -notmatch '^lib/arm64-v8a/[^/]+\.so$') { throw 'Andere architectuur aangetroffen.' }
        $tmp = [IO.Path]::GetTempFileName()
        try {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$tmp,$true)
            $content = [Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($tmp))
            if ($paths.Where({$content.Contains($_,[StringComparison]::OrdinalIgnoreCase)}).Count) {
                throw "Lokaal gebruikerspad gevonden in $($entry.Name)."
            }
            $headers = & "$Llvm/llvm-readelf.exe" --file-header --program-headers --wide $tmp
            $segments = $headers | Where-Object {$_ -match '^\s*LOAD\s+'}
            if ($LASTEXITCODE -or !($headers -match 'Machine:\s+AArch64') -or !$segments) { throw 'Geen ARM64 ELF.' }
            $align = @($segments | ForEach-Object { [Convert]::ToInt64(($_.Trim() -split '\s+')[-1],16) })
            if ($align.Where({$_ -lt 16384}).Count) { throw "Uitlijning van $($entry.Name) is kleiner dan 16 KiB." }
            "$($entry.Name) ARM64 · minimale uitlijning $(($align | Measure-Object -Minimum).Minimum) bytes"
            $needed = @($needed | Where-Object {$_ -ne $entry.Name})
            if ($entry.Name -eq 'libshooting_companion_vision.so') {
                $symbols = & "$Llvm/llvm-readelf.exe" --dyn-syms --wide $tmp
                foreach ($api in @('sc_vision_run_job_v3','sc_vision_paper_v1','sc_vision_capabilities','sc_vision_abi_version')) {
                    if (!($symbols -match "\s$api$")) {throw "Ontbrekend FFI-symbool $api"}
                }
            }
        } finally { Remove-Item -LiteralPath $tmp -Force }
    }
    if ($needed.Count) { throw "Bibliotheken ontbreken: $needed" }
} finally { $archive.Dispose() }
"SHA-256 $((Get-FileHash -LiteralPath $absolute -Algorithm SHA256).Hash.ToLowerInvariant())"
'APK-controle geslaagd. Test de functies afzonderlijk op Android.'
