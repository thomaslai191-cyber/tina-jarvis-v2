
$projectPath = "D:\Projects\FlutterApps\tina_jarvis"
$flutterPath = "D:\Projects\flutter\bin\flutter.bat"

$env:JAVA_HOME = "D:\Android\android-studio\jbr"
$env:ANDROID_HOME = "D:\Android\Sdk"
$env:PATH = "$env:JAVA_HOME\bin;$env:ANDROID_HOME\cmdline-tools\latest\bin;$env:ANDROID_HOME\platform-tools;$env:PATH"

Set-Location $projectPath

Write-Host "[1/3] Cleaning..." -ForegroundColor Yellow
& $flutterPath clean 2>&1

Write-Host "[2/3] Getting dependencies..." -ForegroundColor Yellow
& $flutterPath pub get 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "FAILED" -ForegroundColor Red
    exit 1
}

Write-Host "[3/3] Building APK (this takes 3-5 minutes)..." -ForegroundColor Yellow
& $flutterPath build apk --debug 2>&1

if ($LASTEXITCODE -eq 0) {
    Write-Host "SUCCESS!" -ForegroundColor Green
    exit 0
} else {
    Write-Host "FAILED" -ForegroundColor Red
    exit 1
}
