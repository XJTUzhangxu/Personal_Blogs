# deploy.ps1 - Hugo website one-click deployment script
# Run with: powershell -ExecutionPolicy Bypass -File .\deploy.ps1

Write-Host "=== Hugo Personal Website Deployment ===" -ForegroundColor Cyan
Write-Host "Step 1: Building static files..." -ForegroundColor Green

# 设置生产环境变量（影响资源优化、URL 生成等）
$env:HUGO_ENV = "production"
$env:HUGO_ENVIRONMENT = "production"

hugo --minify --cleanDestinationDir

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: Hugo build failed! Please check messages above." -ForegroundColor Red
    exit 1
}

Write-Host "Build completed." -ForegroundColor Green
Write-Host "Step 2: Uploading to server..." -ForegroundColor Green

$keyPath = "D:\xu.zhang\My_BlogSite\.ssh\39.105.127.1_id_ed25519"
$remotePath = "root@39.105.127.1:/www/wwwroot/www.zhangxu6.com/"

scp -r -i $keyPath "public/*" $remotePath

if ($LASTEXITCODE -eq 0) {
    Write-Host "DEPLOYMENT SUCCESSFUL!" -ForegroundColor Green
    Write-Host "Visit: https://www.zhangxu6.com" -ForegroundColor Green
} else {
    Write-Host "`Upload failed. Check SSH key and connection." -ForegroundColor Red
    Write-Host "Alternative: Use WinSCP to upload the 'public' folder." -ForegroundColor Yellow
}

Write-Host "`nTip: After updating blog posts, run this script again." -ForegroundColor Cyan


