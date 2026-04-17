@echo off
cd /d D:\Projects\FlutterApps\tina_jarvis
echo ===================================
echo TINA JARVIS - Build and Release
echo ===================================
echo.

echo [1/5] Cleaning...
D:\Projects\flutter\bin\flutter.bat clean

echo [2/5] Getting dependencies...
D:\Projects\flutter\bin\flutter.bat pub get
if %errorlevel% neq 0 (
    echo ERROR: Failed to get dependencies
    pause
    exit /b 1
)

echo [3/5] Analyzing...
D:\Projects\flutter\bin\flutter.bat analyze --no-pub

echo [4/5] Building APK...
D:\Projects\flutter\bin\flutter.bat build apk --debug
if %errorlevel% neq 0 (
    echo ERROR: Build failed
    pause
    exit /b 1
)

echo [5/5] Success!
echo.
set "apkPath=D:\Projects\FlutterApps\tina_jarvis\build\app\outputs\flutter-apk\app-debug.apk"

echo APK Location:
echo %apkPath%

for %%F in ("%apkPath%") do set "size=%%~zF"
set /a sizeMB=%size%/1048576
echo Size: %sizeMB% MB

echo.
echo ===================================
echo Opening APK folder...
echo ===================================
explorer "D:\Projects\FlutterApps\tina_jarvis\build\app\outputs\flutter-apk"

echo.
pause
