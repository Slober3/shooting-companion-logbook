param([switch]$LargeArchive,[string]$Emulator)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/..").Path
function Invoke-LogbookCheck {
    param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE) {throw "Controle mislukt voor $Program $Arguments"}
}
foreach($package in 'domain','target_profiles','scoring','photo_geometry','vision_api','vision_ffi','mobile'){
    $app=$package -eq 'mobile'
    $folder=if ($app) {"$root/apps/mobile"} else {"$root/packages/$package"}
    Push-Location -LiteralPath $folder
    try {
        $flutter=$app -or $package -eq 'vision_ffi'
        if($flutter) {
            Invoke-LogbookCheck flutter @('pub','get','--enforce-lockfile')
            Invoke-LogbookCheck flutter @('test','--no-pub','--reporter','expanded')
        } else {
            Invoke-LogbookCheck dart @('pub','get','--enforce-lockfile')
            Invoke-LogbookCheck dart @('test','--reporter','expanded')
        }
        if ($app) {
            Invoke-LogbookCheck dart @('analyze','lib','test','test_support','integration_test')
            if($LargeArchive) {
                Invoke-LogbookCheck flutter @('test','--no-pub','--reporter','expanded','--dart-define=LARGE_ARCHIVE=true','test/large_archive_test.dart')
            }
            if($Emulator){
                if($Emulator -notmatch '^emulator-\d+$') {throw 'Gebruik een lege testemulator.'}
                & "$PSScriptRoot/test-native.ps1" -Emulator $Emulator
                Invoke-LogbookCheck flutter @('test','--no-pub','--reporter','expanded','integration_test/offline_test.dart','-d',$Emulator)
                Invoke-LogbookCheck flutter @('test','--no-pub','--reporter','expanded','integration_test/partial_test.dart','-d',$Emulator)
            }
        }
    } finally {Pop-Location}
}
