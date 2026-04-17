# TINA JARVIS - Auto Build & Release Script
# 自动构建 APK 并上传到 GitHub Releases
# ============================================================================

param(
    [string]$Token = "",  # GitHub Token，可以外部传入
    [string]$Version = "v1.0.0"
)

Write-Host ""
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "🚀 TINA JARVIS - 自动构建 & 发布" -ForegroundColor Cyan  
Write-Host "==========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "流程: 构建 → 验证 → 创建 Release → 上传 APK"
Write-Host ""

$startTime = Get-Date
$projectPath = "D:\Projects\FlutterApps\tina_jarvis"
$flutterPath = "D:\Projects\flutter\bin\flutter.bat"
$repoOwner = "thomaslai191-cyber"
$repoName = "tina-jarvis"

# 如果没有提供 token，提示用户输入
if ([string]::IsNullOrEmpty($Token)) {
    Write-Host "请输入 GitHub Token (或留空跳过发布):" -ForegroundColor Yellow
    $Token = Read-Host
    if ([string]::IsNullOrEmpty($Token)) {
        Write-Host "      ⏭️  跳过 GitHub 发布" -ForegroundColor Gray
    }
}

# 检查路径
if (-not (Test-Path $projectPath)) {
    Write-Host "❌ 项目路径不存在: $projectPath" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $flutterPath)) {
    Write-Host "❌ Flutter 不存在: $flutterPath" -ForegroundColor Red
    exit 1
}

Set-Location $projectPath

# Step 1: Clean
Write-Host "[1/6] 清理项目..." -ForegroundColor Yellow
& $flutterPath clean 2>&1 | Out-Null
Write-Host "      ✅ 完成" -ForegroundColor Green

# Step 2: Get dependencies  
Write-Host "[2/6] 获取依赖 (可能需要几分钟)..." -ForegroundColor Yellow
$depResult = & $flutterPath pub get 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "      ❌ 依赖获取失败" -ForegroundColor Red
    exit 1
}
Write-Host "      ✅ 完成" -ForegroundColor Green

# Step 3: Analyze (检查代码问题)
Write-Host "[3/6] 分析代码..." -ForegroundColor Yellow
& $flutterPath analyze --no-pub 2>&1 | Out-Null
Write-Host "      ✅ 完成" -ForegroundColor Green

# Step 4: Build APK
Write-Host "[4/6] 构建 APK Debug (需要 3-5 分钟)..." -ForegroundColor Yellow
Write-Host "      ⏳ 正在编译..." -ForegroundColor Gray

$buildOutput = & $flutterPath build apk --debug --verbose 2>&1
$buildExitCode = $LASTEXITCODE

# 保存日志
$buildOutput | Out-File -FilePath "$projectPath\build_log.txt" -Encoding UTF8

if ($buildExitCode -ne 0) {
    Write-Host "      ❌ 构建失败!" -ForegroundColor Red
    Write-Host ""
    Write-Host "错误日志: $projectPath\build_log.txt" -ForegroundColor Red
    Write-Host ""
    exit 1
}

Write-Host "      ✅ 构建成功!" -ForegroundColor Green

# Step 5: Verify APK
Write-Host "[5/6] 验证 APK..." -ForegroundColor Yellow

$apkPath = "$projectPath\build\app\outputs\flutter-apk\app-debug.apk"
if (-not (Test-Path $apkPath)) {
    Write-Host "      ❌ APK 文件未找到: $apkPath" -ForegroundColor Red
    exit 1
}

$fileInfo = Get-Item $apkPath
$sizeMB = [math]::Round($fileInfo.Length / 1MB, 2)

Write-Host "      ✅ APK 验证成功!" -ForegroundColor Green
Write-Host "      📦 大小: $sizeMB MB" -ForegroundColor Cyan

# Step 6: Create GitHub Release and Upload APK
Write-Host ""
Write-Host "[6/6] 上传 APK 到 GitHub Releases..." -ForegroundColor Yellow

# 使用 GitHub API 创建 Release
$releaseBody = @"
{
    "tag_name": "$Version",
    "target_commitish": "main",
    "name": "TINA JARVIS $Version",
    "body": "🤖 TINA - JARVIS Style Voice Assistant\\n\\n📱 Android APK 发布版本\\n\\n✨ 功能:\\n- 钢铁侠风格 HUD 界面\\n- 语音识别 (长按说话)\\n- TTS 语音回复\\n- WebSocket 连接 Hermes Agent\\n- Windows 电脑控制\\n\\n📊 APK 大小: $sizeMB MB\\n\\n🔧 下一步:\\n1. 下载并安装 APK\\n2. 运行 Windows Bridge (tina_bridge.py)\\n3. 在 App 设置中配置服务器地址\\n4. 开始语音对话!",
    "draft": false,
    "prerelease": false
}
"@

# 创建 Release
Write-Host "      📝 创建 Release $Version..." -ForegroundColor Gray

try {
    $releaseResponse = Invoke-RestMethod -Uri "https://api.github.com/repos/$repoOwner/$repoName/releases" `
        -Method POST `
        -Headers @{
            "Authorization" = "token $Token"
            "Accept" = "application/vnd.github.v3+json"
        } `
        -ContentType "application/json" `
        -Body $releaseBody
    
    $uploadUrl = $releaseResponse.upload_url
    $uploadUrl = $uploadUrl -replace "{\\?name,label}", "?name=app-debug.apk"
    
    Write-Host "      ✅ Release 创建成功!" -ForegroundColor Green
    
    # 上传 APK
    Write-Host "      📤 上传 APK 中..." -ForegroundColor Gray
    
    $fileContent = [System.IO.File]::ReadAllBytes($apkPath)
    
    Invoke-RestMethod -Uri $uploadUrl `
        -Method POST `
        -Headers @{
            "Authorization" = "token $Token"
            "Content-Type" = "application/vnd.android.package-archive"
        } `
        -Body $fileContent
    
    Write-Host "      ✅ APK 上传成功!" -ForegroundColor Green
    
    $releaseUrl = $releaseResponse.html_url
    
} catch {
    Write-Host "      ⚠️  上传失败: $_" -ForegroundColor Yellow
    Write-Host "      手动上传 APK:" -ForegroundColor Yellow
}

# Summary
$endTime = Get-Date
$duration = [math]::Round(($endTime - $startTime).TotalMinutes, 2)

Write-Host ""
Write-Host "==========================================" -ForegroundColor Green
Write-Host "🎉 全部完成!" -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Green
Write-Host ""
Write-Host "📦 APK 文件:" -ForegroundColor Cyan
Write-Host "   本地: $apkPath" -ForegroundColor White
Write-Host "   大小: $sizeMB MB" -ForegroundColor White
Write-Host ""
Write-Host "⏱️  总耗时: $duration 分钟" -ForegroundColor Cyan
Write-Host ""

if ($releaseUrl) {
    Write-Host "🌐 GitHub Release:" -ForegroundColor Yellow
    Write-Host "   $releaseUrl" -ForegroundColor White
    Write-Host ""
}

Write-Host "==========================================" -ForegroundColor Green

# 打开 APK 文件夹
$apkFolder = Split-Path $apkPath
Start-Process explorer.exe $apkFolder

Write-Host ""
Write-Host "📱 安装 APK:" -ForegroundColor Cyan
Write-Host "   方法1: adb install $apkPath" -ForegroundColor White
Write-Host "   方法2: flutter install" -ForegroundColor White
Write-Host "   方法3: 复制到手机手动安装" -ForegroundColor White
Write-Host ""
