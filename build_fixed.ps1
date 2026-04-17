# TINA JARVIS Build Script - Fixed
# Run this in PowerShell

# Set environment variables
$env:JAVA_HOME = "D:\Android\android-studio\jbr"
$env:ANDROID_HOME = "D:\Android\Sdk"
$env:PATH = "$env:JAVA_HOME\bin;$env:ANDROID_HOME\cmdline-tools\latest\bin;$env:ANDROID_HOME\platform-tools;$env:PATH"

Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "Building Tina Jarvis APK (Fixed)" -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host ""

# Step 1: Clean
Write-Host "[1/4] Cleaning..." -ForegroundColor Yellow
D:\Projects\flutter\bin\flutter.bat clean 2>$null
Write-Host "      Done" -ForegroundColor Green

# Step 2: Get dependencies
Write-Host "[2/4] Getting dependencies..." -ForegroundColor Yellow
$result = D:\Projects\flutter\bin\flutter.bat pub get 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "      Failed!" -ForegroundColor Red
    exit 1
}
Write-Host "      Done" -ForegroundColor Green

# Step 3: Analyze
Write-Host "[3/4] Analyzing..." -ForegroundColor Yellow
D:\Projects\flutter\bin\flutter.bat analyze --no-pub 2>$null
Write-Host "      Done" -ForegroundColor Green

# Step 4: Build APK
Write-Host "[4/4] Building APK (3-5 minutes)..." -ForegroundColor Yellow
Write-Host "      Building..." -ForegroundColor Gray

$buildResult = D:\Projects\flutter\bin\flutter.bat build apk --debug --verbose 2>&1
$buildExitCode = $LASTEXITCODE

# Save log
$buildResult | Out-File -FilePath "D:\Projects\FlutterApps\tina_jarvis\build_output.txt" -Encoding UTF8

if ($buildExitCode -ne 0) {
    Write-Host "      Build Failed!" -ForegroundColor Red
    Write-Host ""
    Write-Host "Check: D:\Projects\FlutterApps\tina_jarvis\build_output.txt" -ForegroundColor Yellow
    Write-Host ""
    exit 1
}

# Check APK
$apkPath = "D:\Projects\FlutterApps\tina_jarvis\build\app\outputs\flutter-apk\app-debug.apk"
if (Test-Path $apkPath) {
    $size = (Get-ChildItem $apkPath).Length / 1MB
    $sizeStr = [math]::Round($size, 2)
    
    Write-Host "      Success!" -ForegroundColor Green
    Write-Host ""
    Write-Host "==========================================" -ForegroundColor Green
    Write-Host "APK Built Successfully!" -ForegroundColor Green
    Write-Host "==========================================" -ForegroundColor Green
    Write-Host ""
    Write-Host "Location: $apkPath" -ForegroundColor Cyan
    Write-Host "Size: $sizeStr MB" -ForegroundColor Cyan
    Write-Host ""
    
    # Open folder
    Start-Process explorer.exe "$(Split-Path $apkPath)"
    
    Write-Host "Next: Upload to GitHub Release" -ForegroundColor Yellow
    Write-Host ""
    
} else {
    Write-Host "APK not found!" -ForegroundColor Red
}
