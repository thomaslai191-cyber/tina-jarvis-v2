
# TINA JARVIS Auto Build Script
$ErrorActionPreference = "Stop"

$projectPath = "D:\Projects\FlutterApps\tina_jarvis"
$flutterPath = "D:\Projects\flutter\bin\flutter.bat"
$outputLog = "D:\Projects\FlutterApps\tina_jarvis\build_automation.log"

# 设置环境变量
$env:JAVA_HOME = "D:\Android\android-studio\jbr"
$env:ANDROID_HOME = "D:\Android\Sdk"
$env:PATH = "$env:JAVA_HOME\bin;$env:ANDROID_HOME\cmdline-tools\latest\bin;$env:ANDROID_HOME\platform-tools;$env:PATH"

# 开始日志
"TINA JARVIS Build Started: $(Get-Date)" | Out-File $outputLog

Set-Location $projectPath

# Step 1: Clean
Write-Host "[1/6] Cleaning project..." -ForegroundColor Yellow
& $flutterPath clean 2>&1 | Tee-Object -FilePath $outputLog -Append
if ($LASTEXITCODE -ne 0) { throw "Flutter clean failed" }

# Step 2: Get dependencies
Write-Host "[2/6] Getting dependencies..." -ForegroundColor Yellow
& $flutterPath pub get 2>&1 | Tee-Object -FilePath $outputLog -Append
if ($LASTEXITCODE -ne 0) { throw "Flutter pub get failed" }

# Step 3: Analyze
Write-Host "[3/6] Analyzing code..." -ForegroundColor Yellow
& $flutterPath analyze --no-pub 2>&1 | Tee-Object -FilePath $outputLog -Append
# 分析失败不算致命错误，继续

# Step 4: Build APK
Write-Host "[4/6] Building APK Debug..." -ForegroundColor Yellow
Write-Host "      This may take 3-5 minutes..." -ForegroundColor Gray
$buildOutput = & $flutterPath build apk --debug --verbose 2>&1
$buildOutput | Tee-Object -FilePath $outputLog -Append

if ($LASTEXITCODE -eq 0) {
    Write-Host "      ✅ Build successful!" -ForegroundColor Green
    
    # Step 5: Verify APK
    $apkPath = "$projectPath\build\app\outputs\flutter-apk\app-debug.apk"
    if (Test-Path $apkPath) {
        $size = (Get-Item $apkPath).Length / 1MB
        Write-Host "[5/6] APK verified: $([math]::Round($size, 2)) MB" -ForegroundColor Green
        
        # Copy to project root for easy access
        Copy-Item $apkPath "$projectPath\tina-jarvis-v1.0.0.apk" -Force
        Write-Host "      ✅ APK copied to project root" -ForegroundColor Green
        
        # Create success marker
        "SUCCESS" | Out-File "$projectPath\BUILD_SUCCESS.txt"
        Get-Date | Out-File "$projectPath\BUILD_SUCCESS.txt" -Append
        "APK_SIZE_MB:$([math]::Round($size, 2))" | Out-File "$projectPath\BUILD_SUCCESS.txt" -Append
        
        Write-Host "[6/6] Build complete! ✅" -ForegroundColor Green
        Write-Host "" -ForegroundColor Green
        Write-Host "========================================" -ForegroundColor Green
        Write-Host " APK Ready: tina-jarvis-v1.0.0.apk" -ForegroundColor Green
        Write-Host "========================================" -ForegroundColor Green
        exit 0
    } else {
        throw "APK file not found after build"
    }
} else {
    Write-Host "      ❌ Build failed!" -ForegroundColor Red
    "FAILED" | Out-File "$projectPath\BUILD_FAILED.txt"
    exit 1
}
