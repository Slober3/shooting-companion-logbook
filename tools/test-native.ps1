param([Parameter(Mandatory)][string]$Emulator, [string]$Sdk=$env:OPENCV_ANDROID_SDK)
$ErrorActionPreference='Stop'
if($Emulator -notmatch '^emulator-\d+$'){throw 'Alleen een testemulator is toegestaan.'}
$root=(Resolve-Path "$PSScriptRoot/..").Path
$cvDir="$Sdk/sdk/native/jni" -replace '\\','/'
$ndk="$env:ANDROID_HOME/ndk/28.2.13676358"
$cm="$env:ANDROID_HOME/cmake/3.22.1/bin"
$dir="$root/build/native"
$adb="$env:ANDROID_HOME/platform-tools/adb.exe"
& "$cm/cmake.exe" -S "$root/native/vision_core" -B $dir -G Ninja "-DCMAKE_MAKE_PROGRAM=$cm/ninja.exe" "-DCMAKE_TOOLCHAIN_FILE=$ndk/build/cmake/android.toolchain.cmake" -DANDROID_ABI=x86_64 -DANDROID_PLATFORM=android-33 -DANDROID_STL=c++_shared "-DOpenCV_DIR=$cvDir" -DSC_VISION_WARNINGS_AS_ERRORS=ON -DCMAKE_BUILD_TYPE=Release
if($LASTEXITCODE){throw 'CMake'}
& "$cm/cmake.exe" --build $dir -j 2
if($LASTEXITCODE){throw 'Native build'}
$remote='/data/local/tmp/sc-logbook-native'
& $adb -s $Emulator shell mkdir -p $remote
& $adb -s $Emulator push "$dir/vision_core_tests" "$dir/opencv_candidate_detector_tests" "$dir/vision_c_abi_smoke" "$dir/libshooting_companion_vision.so" "$ndk/toolchains/llvm/prebuilt/windows-x86_64/sysroot/usr/lib/x86_64-linux-android/libc++_shared.so" "$root/native/vision_core/test/fixtures/checkerboard.pgm" "$remote/"
if($LASTEXITCODE){throw 'Kopiëren naar emulator mislukt'}
& $adb -s $Emulator shell "cd $remote && chmod 755 *_tests vision_c_abi_smoke && export LD_LIBRARY_PATH=. && ./vision_core_tests checkerboard.pgm && ./vision_c_abi_smoke checkerboard.pgm && ./opencv_candidate_detector_tests"
if ($LASTEXITCODE){throw 'Native tests mislukt'}
