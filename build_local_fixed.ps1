# TINA JARVIS - Windows Local Build Script (Fixed)
# ============================================================================

Write-Host ""
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "TINA JARVIS - Windows Local Build" -ForegroundColor Cyan  
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host ""

$startTime = Get-Date
$projectPath = "D:\Projects\FlutterApps\tina_jarvis"
$flutterPath = "D:\Projects\flutter\bin\flutter.bat"

# Set environment variables
Write-Host "[Setup] Configuring environment..." -ForegroundColor Yellow
$env:JAVA_HOME = "D:\Android\android-studio\jbr"
$env:ANDROID_HOME = "D:\Android\Sdk"
$env:Path = "$env:JAVA_HOME\bin;$env:ANDROID_HOME\cmdline-tools\latest\bin;$env:ANDROID_HOME\platform-tools;$env:Path"
Write-Host "   JAVA_HOME: $env:JAVA_HOME" -ForegroundColor Gray
Write-Host "   ANDROID_HOME: $env:ANDROID_HOME" -ForegroundColor Gray
Write-Host ""

# Check paths
if (-not (Test-Path $projectPath)) {
    Write-Host "ERROR: Project path not found: $projectPath" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $flutterPath)) {
    Write-Host "ERROR: Flutter not found: $flutterPath" -ForegroundColor Red
    exit 1
}

Set-Location $projectPath

# Step 1: Clean
Write-Host "[1/5] Cleaning project..." -ForegroundColor Yellow
& $flutterPath clean 2>&1 | Out-Null
Write-Host "      Done" -ForegroundColor Green

# Step 2: Get dependencies  
Write-Host "[2/5] Getting dependencies (may take few minutes)..." -ForegroundColor Yellow
$depResult = & $flutterPath pub get 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "      FAILED: Dependency error" -ForegroundColor Red
    Write-Host $depResult -ForegroundColor Red
    exit 1
}
Write-Host "      Done" -ForegroundColor Green

# Step 3: Analyze
Write-Host "[3/5] Analyzing code..." -ForegroundColor Yellow
$analyzeResult = & $flutterPath analyze --no-pub 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "      Warning: Code issues found" -ForegroundColor Yellow
    $analyzeResult | Select-String "error" | ForEach-Object { Write-Host "      $_" -ForegroundColor Yellow }
}
Write-Host "      Done" -ForegroundColor Green

# Step 4: Build APK
Write-Host "[4/5] Building APK Debug (3-5 minutes)..." -ForegroundColor Yellow
Write-Host "      Compiling..." -ForegroundColor Gray

$buildResult = & $flutterPath build apk --debug 2>&1
$buildExitCode = $LASTEXITCODE

if ($buildExitCode -ne 0) {
    Write-Host "      FAILED: Build error" -ForegroundColor Red
    Write-Host ""
    Write-Host "Error details:" -ForegroundColor Red
    $buildResult | Select-String "FAILURE|Exception|Error" | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    Write-Host ""
    Write-Host "Full log saved to: $projectPath\build_log.txt"
    $buildResult | Out-File -FilePath "$projectPath\build_log.txt"
    exit 1
}

Write-Host "      Success!" -ForegroundColor Green

# Step 5: Verify
Write-Host "[5/5] Verifying APK..." -ForegroundColor Yellow

$apkPath = "$projectPath\build\app\outputs\flutter-apk\app-debug.apk"
if (Test-Path $apkPath) {
    $fileInfo = Get-Item $apkPath
    $sizeMB = [math]::Round($fileInfo.Length / 1MB, 2)
    
    $endTime = Get-Date
    $duration = [math]::Round(($endTime - $startTime).TotalMinutes, 2)
    
    Write-Host "      Verified!" -ForegroundColor Green
    Write-Host ""
    Write-Host "==========================================" -ForegroundColor Green
    Write-Host "BUILD COMPLETE!" -ForegroundColor Green
    Write-Host "==========================================" -ForegroundColor Green
    Write-Host ""
    Write-Host "APK File:" -ForegroundColor Cyan
    Write-Host "   Path: $apkPath" -ForegroundColor White
    Write-Host "   Size: $sizeMB MB" -ForegroundColor White
    Write-Host "   Time: $duration minutes" -ForegroundColor White
    Write-Host ""
    Write-Host "Install to phone:" -ForegroundColor Yellow
    Write-Host "   Method 1: $flutterPath install" -ForegroundColor Gray
    Write-Host "   Method 2: adb install $apkPath" -ForegroundColor Gray
    Write-Host "   Method 3: Copy APK to phone manually" -ForegroundColor Gray
    Write-Host ""
    Write-Host "==========================================" -ForegroundColor Green
    
    # Open folder
    $apkFolder = Split-Path $apkPath
    Write-Host "Opening APK folder..." -ForegroundColor Cyan
    Start-Process explorer.exe $apkFolder
    
    # Upload to GitHub (if build successful)
    Write-Host ""
    Write-Host "Uploading to GitHub..." -ForegroundColor Cyan
    # TODO: Implement GitHub upload
    
} else {
    Write-Host "      ERROR: APK file not found" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "Press any key to exit..." -ForegroundColor Gray
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
