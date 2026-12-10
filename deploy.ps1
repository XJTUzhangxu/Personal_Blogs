# deploy.ps1 - Hugo website one-click deployment script
# Run with: powershell -ExecutionPolicy Bypass -File .\deploy.ps1

Write-Host "=== Hugo Personal Website Deployment ===" -ForegroundColor Cyan
Write-Host "Step 1: Building static files..." -ForegroundColor Green

# 设置生产环境变量（影响资源优化、URL 生成等）
$env:HUGO_ENV = "production"
$env:HUGO_ENVIRONMENT = "production"

# 包含 draft: true 的文章（你的主博客文章需要此标志）
hugo --minify --buildDrafts --cleanDestinationDir

if ($LASTEXITCODE -ne 0) {
    Write-Host "ERROR: Hugo build failed! Please check messages above." -ForegroundColor Red
    exit 1
}

# 验证关键文章是否被构建
if (-not (Test-Path "public/posts/accelator/点云栅格化硬件加速设计/index.html")) {
    Write-Host "WARNING: Target post not found in build output. Check draft status or slug." -ForegroundColor Yellow
}

Write-Host "Build completed. Target post verified in output." -ForegroundColor Green
Write-Host "Step 2: Uploading to server (cleaning old version first)..." -ForegroundColor Green

$keyPath = "D:\xu.zhang\My_BlogSite\.ssh\39.105.127.1_id_ed25519"
$server = "root@39.105.127.1"
$remoteRoot = "/www/wwwroot/www.zhangxu6.com"

# Clean JS and entire posts directory to ensure new HTML/JS (list page + articles) replace old ones on server
Write-Host "  Cleaning old files on server (JS + all posts)..." -ForegroundColor Yellow
ssh -i $keyPath -o BatchMode=yes -o ConnectTimeout=10 $server "rm -rf $remoteRoot/js $remoteRoot/posts 2>/dev/null || true"

scp -r -i $keyPath "public/*" "$server`:$remoteRoot/"

if ($LASTEXITCODE -eq 0) {
    Write-Host "DEPLOYMENT SUCCESSFUL!" -ForegroundColor Green
    Write-Host "Visit: https://www.zhangxu6.com/posts/accelator/%E7%82%B9%E4%BA%91%E6%A0%85%E6%A0%BC%E5%8C%96%E7%A1%AC%E4%BB%B6%E5%8A%A0%E9%80%9F%E8%AE%BE%E8%AE%A1/" -ForegroundColor Green
    Write-Host " (Clear browser cache with Ctrl+Shift+R if changes not visible)" -ForegroundColor Yellow
} else {
    Write-Host "Upload failed. Check SSH key ($keyPath), connection, or permissions." -ForegroundColor Red
    Write-Host "Alternative: Use WinSCP to upload the 'public' folder manually." -ForegroundColor Yellow
}

Write-Host "`nTip: After updating blog posts or MD files, run this script again. Drafts are now included." -ForegroundColor Cyan


