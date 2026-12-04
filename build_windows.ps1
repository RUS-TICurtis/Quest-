param(
    [string]$OutputDir = "build\windows_dist",
    [switch]$CreateMsix = $false,
    [switch]$Clean = $false,
    [switch]$SkipAnalyze = $false
)

Write-Host "=======================================================" -ForegroundColor Cyan
Write-Host " Quest - Windows Release & Package Builder" -ForegroundColor Cyan
Write-Host " Target Output Directory: $OutputDir" -ForegroundColor White
Write-Host " MSIX Generation:         $CreateMsix" -ForegroundColor White
Write-Host "=======================================================" -ForegroundColor Cyan

# Optional Clean
if ($Clean) {
    Write-Host "`n[*] Cleaning previous build artifacts..." -ForegroundColor Yellow
    flutter clean
}

# 1. Codebase Analysis
if (-not $SkipAnalyze) {
    Write-Host "`n[1/4] Running Code Quality Check (flutter analyze)..." -ForegroundColor Yellow
    flutter analyze
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Analysis errors detected. Fix issues before building." -ForegroundColor Red
        exit 1
    }
    Write-Host "Code analysis passed with 0 errors!" -ForegroundColor Green
} else {
    Write-Host "`n[1/4] Skipping flutter analyze (-SkipAnalyze set)." -ForegroundColor Gray
}

# 2. Build Windows Release Executable
Write-Host "`n[2/4] Building Windows Release Executable..." -ForegroundColor Yellow

# Workaround for agora_rtc_engine Windows CMake symlink extraction bug:
# Resolve CMAKE_CURRENT_SOURCE_DIR via REAL_PATH in DownloadSDK.cmake if needed.
$AgoraDownloadCmake = "windows\flutter\ephemeral\.plugin_symlinks\agora_rtc_engine\windows\cmake\DownloadSDK.cmake"
if (Test-Path $AgoraDownloadCmake) {
    $CmakeContent = Get-Content $AgoraDownloadCmake -Raw
    if ($CmakeContent -notmatch "REAL_CURRENT_SOURCE_DIR") {
        Write-Host "Patching agora_rtc_engine DownloadSDK.cmake for Windows symlink safety..." -ForegroundColor Gray
        $CmakeContent = $CmakeContent -replace 'set\(IRIS_DOWNLOAD_PATH "\$\{CMAKE_CURRENT_SOURCE_DIR\}/third_party/iris"\)', "file(REAL_PATH `"`${CMAKE_CURRENT_SOURCE_DIR}`" REAL_CURRENT_SOURCE_DIR)`nset(IRIS_DOWNLOAD_PATH `"`${REAL_CURRENT_SOURCE_DIR}/third_party/iris`")"
        $CmakeContent = $CmakeContent -replace 'set\(NATIVE_DOWNLOAD_PATH "\$\{CMAKE_CURRENT_SOURCE_DIR\}/third_party/native"\)', 'set(NATIVE_DOWNLOAD_PATH "${REAL_CURRENT_SOURCE_DIR}/third_party/native")'
        Set-Content -Path $AgoraDownloadCmake -Value $CmakeContent -NoNewline
    }
}

# Guard against stale CMakeCache.txt pointing CMAKE_INSTALL_PREFIX to Program Files
$CMakeCache = "build\windows\x64\CMakeCache.txt"
if (Test-Path $CMakeCache) {
    $CacheText = Get-Content $CMakeCache -Raw
    if ($CacheText -match "CMAKE_INSTALL_PREFIX:PATH=C:/Program Files") {
        Write-Host "Removing stale CMakeCache.txt (Program Files install prefix)..." -ForegroundColor Gray
        Remove-Item -LiteralPath $CMakeCache -Force
    }
}

flutter build windows --release
if ($LASTEXITCODE -ne 0) {
    Write-Host "Flutter windows release build failed!" -ForegroundColor Red
    exit $LASTEXITCODE
}

# 3. Create Custom Output Directory
$ReleaseFolder = "build\windows\x64\runner\Release"
if (-not (Test-Path $ReleaseFolder)) {
    Write-Host "Release folder not found: $ReleaseFolder" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

$PortableFolder = Join-Path $OutputDir "Quest_Windows_Portable"
if (Test-Path $PortableFolder) {
    Remove-Item $PortableFolder -Recurse -Force
}

Write-Host "`n[3/4] Packaging Standalone Portable App Directory..." -ForegroundColor Yellow
Copy-Item -Path $ReleaseFolder -Destination $PortableFolder -Recurse -Force

# Strip large debug symbol files (*.pdb) from distribution folder (saves ~80-120 MB)
$PdbFiles = Get-ChildItem -Path $PortableFolder -Filter "*.pdb" -Recurse
if ($PdbFiles) {
    Write-Host "Stripping $(($PdbFiles.Count)) debug symbol (.pdb) file(s) for slim distribution..." -ForegroundColor Gray
    $PdbFiles | Remove-Item -Force
}

# Strip unused Agora optional AI/beauty/extension DLLs (~37+ MB saved; core RTC audio/video remains intact)
$UnusedAgoraDlls = @(
    "libagora_lip_sync_extension.dll",
    "libagora_clear_vision_extension.dll",
    "libagora_spatial_audio_extension.dll",
    "libagora_ai_noise_suppression_extension.dll",
    "libagora_ai_noise_suppression_ll_extension.dll",
    "libagora_face_capture_extension.dll",
    "libagora_segmentation_extension.dll",
    "libagora_ai_echo_cancellation_extension.dll",
    "libagora_ai_echo_cancellation_ll_extension.dll",
    "libagora_video_av1_encoder_extension.dll",
    "libagora_audio_beauty_extension.dll",
    "libagora_content_inspect_extension.dll",
    "libagora_video_quality_analyzer_extension.dll",
    "libagora_face_detection_extension.dll",
    "libagora_screen_capture_extension.dll"
)
$RemovedAgora = 0
foreach ($dll in $UnusedAgoraDlls) {
    $dllPath = Join-Path $PortableFolder $dll
    if (Test-Path $dllPath) {
        Remove-Item -LiteralPath $dllPath -Force
        $RemovedAgora++
    }
}
if ($RemovedAgora -gt 0) {
    Write-Host "Stripped $RemovedAgora unused Agora extension DLL(s) for slim distribution." -ForegroundColor Gray
}

# Calculate Portable Folder Size
$FolderSizeBytes = (Get-ChildItem -Path $PortableFolder -Recurse | Measure-Object -Property Length -Sum).Sum
$FolderSizeMB = [math]::Round($FolderSizeBytes / 1MB, 2)
Write-Host "Portable folder created at: $PortableFolder ($FolderSizeMB MB)" -ForegroundColor Green

# 4. Generate Compressed Portable ZIP
$ZipPath = Join-Path $OutputDir "Quest_Windows_x64_Portable.zip"
if (Test-Path $ZipPath) {
    Remove-Item $ZipPath -Force
}

Write-Host "`n[4/4] Creating Portable ZIP Archive ($ZipPath)..." -ForegroundColor Yellow
Compress-Archive -Path "$PortableFolder\*" -DestinationPath $ZipPath -Force
$ZipSizeMB = [math]::Round((Get-Item $ZipPath).Length / 1MB, 2)
Write-Host "Portable ZIP created successfully ($ZipSizeMB MB)!" -ForegroundColor Green

# 5. Optional MSIX Package Generation
if ($CreateMsix) {
    Write-Host "`n[*] Generating Signed/Sideloadable MSIX Package..." -ForegroundColor Yellow
    dart run msix:create
    if ($LASTEXITCODE -eq 0) {
        $MsixSource = Get-ChildItem -Path "build\windows\x64\runner\Release" -Filter "*.msix" | Select-Object -First 1
        if ($MsixSource) {
            $TargetMsix = Join-Path $OutputDir $MsixSource.Name
            Copy-Item -Path $MsixSource.FullName -Destination $TargetMsix -Force
            $MsixSizeMB = [math]::Round((Get-Item $TargetMsix).Length / 1MB, 2)
            Write-Host "MSIX Package ready: $TargetMsix ($MsixSizeMB MB)" -ForegroundColor Green
        }
    } else {
        Write-Host "MSIX generation encountered an issue. Portable ZIP remains intact." -ForegroundColor Yellow
    }
}

Write-Host "`n=======================================================" -ForegroundColor Green
Write-Host "WINDOWS BUILD & PACKAGING COMPLETE!" -ForegroundColor Green
Write-Host "1. Release EXE:       $ReleaseFolder\quest.exe" -ForegroundColor White
Write-Host "2. Portable Folder:   $PortableFolder ($FolderSizeMB MB)" -ForegroundColor White
Write-Host "3. Portable ZIP:      $ZipPath ($ZipSizeMB MB)" -ForegroundColor White
Write-Host "=======================================================" -ForegroundColor Green
