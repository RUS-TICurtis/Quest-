param(
    [string]$OutputDir = "build\windows_dist",
    [switch]$CreateMsix = $false,
    [switch]$Clean = $false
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
Write-Host "`n[1/4] Running Code Quality Check (flutter analyze)..." -ForegroundColor Yellow
flutter analyze
if ($LASTEXITCODE -ne 0) {
    Write-Host "Analysis errors detected. Fix issues before building." -ForegroundColor Red
    exit 1
}
Write-Host "Code analysis passed with 0 errors!" -ForegroundColor Green

# 2. Build Windows Release Executable
Write-Host "`n[2/4] Building Windows Release Executable..." -ForegroundColor Yellow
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
