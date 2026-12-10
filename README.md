# 张旭的个人网站 (Hugo + PaperMod) 使用说明书

这是一个使用 **Hugo** 静态站点生成器 + **PaperMod** 主题构建的个人博客网站。

**特点**：
- 使用 Markdown 写文章即可自动生成漂亮的博客
- SEO 友好、速度快、易维护
- 支持分类、标签、目录、暗黑模式等功能
- 一键部署到你的服务器

**网站地址**：https://www.zhangxu6.com

---

## 一、快速开始

### 1. 项目初始化（从 Git 下载后第一次使用）

```powershell
# 1. 安装 Hugo（推荐以管理员身份运行 PowerShell）
winget install Hugo.Hugo.Extended --accept-package-agreements --accept-source-agreements

# 2. 获取 PaperMod 主题（只需执行一次）
git submodule add https://github.com/adityatelange/hugo-PaperMod.git themes/PaperMod
git submodule update --init --recursive

# 3. 重启 VS Code 或终端，然后验证
hugo version
```

### 2. 永久添加 Hugo 到 Windows 环境变量（解决 "hugo 无法识别" 问题）

如果重启后仍然提示 "hugo 不是内部或外部命令"，请手动添加：

1. 右键 "此电脑" → 属性 → 高级系统设置 → 环境变量
2. 在 "系统变量" 中找到 **Path**，点击编辑
3. 点击 "新建"，添加以下路径（根据你的安装位置，可能为）：
   ```
   C:\Program Files\Hugo\bin
   ```
   或
   ```
   C:\Users\你的用户名\AppData\Local\Microsoft\WinGet\Packages\Hugo.Hugo.Extended_*
   ```
4. 确定后**重启 VS Code**，然后运行 `hugo version` 测试。

**临时解决方法**（当前终端有效，已验证可立即让 `hugo` 命令可用）：
```powershell
# 刷新完整 PATH + 设置开发环境（复制粘贴即可）
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User"); $env:HUGO_ENV = "development"; hugo version
```

### 3. 本地预览

```powershell
# 在项目根目录运行（推荐复制上面的 PATH+ENV 一行后再执行）
hugo server -D
```

然后浏览器打开 `http://localhost:1313` 即可看到效果（修改文件后自动刷新）。**注意**：新增 shortcode（如 `algorithm`）或修改 `extended.css`/`layouts` 后，**必须重启 server**（Ctrl+C 后重新运行）才能生效。

---

## 二、项目结构及修改指南

### 核心修改位置（按重要性排序）：

1. **`content/posts/`**（最常用）
   - 新增博客：在此目录新建 `.md` 文件
   - 修改文章：直接编辑对应 `.md` 文件
   - 前言（frontmatter）格式示例：
     ```yaml
     ---
     title: "文章标题"
     date: 2025-12-10T20:00:00+08:00
     draft: false
     categories: ["技术"]
     tags: ["AI", "学习"]
     description: "一句话摘要..."
     ---
     ```

2. **`hugo.toml`**（全局配置）
   - 修改网站标题、作者、菜单、颜色、首页文案
   - 主要修改 `[params]` 部分（PaperMod 主题参数）
   - `baseURL` 改成你的域名

3. **`assets/css/extended.css`**
   - 修改网站整体样式、颜色、布局
   - 可覆盖 PaperMod 默认样式

4. **`content/resume.md`**
   - 修改简历内容

5. **`static/images/`**
   - 放 Logo、文章图片等静态资源

**不需要修改**：
- `themes/PaperMod/`（主题核心文件）
- `public/`（自动生成，不要手动改）

---

## 三、常用操作

### 1. 新增一篇文章

```powershell
hugo new posts/2025-12-10-我的新博客.md
```

然后编辑生成的文件，写完保存即可。

### 2. 本地测试

```powershell
# 使用开发环境变量
$env:HUGO_ENV = "development"
hugo server -D
```

### 3. 生成静态文件（生产环境）

```powershell
# 设置生产环境变量
$env:HUGO_ENV = "production"
hugo --minify --cleanDestinationDir
```

生成的文件在 `public/` 目录（已压缩优化）。

### 4. 部署到服务器

使用一键脚本（推荐，已内置环境变量处理）：

```powershell
.\deploy.ps1
```

或者手动上传 `public/` 文件夹内容到服务器 `/www/wwwroot/www.zhangxu6.com/` 目录。

---

## 四、PaperMod 主题常用配置（hugo.toml 示例）

```toml
[params]
  author = "张旭"
  description = "技术博客 & 个人作品集"
  defaultTheme = "auto"          # light / dark / auto
  ShowReadingTime = true
  ShowShareButtons = true
  ShowToc = true                 # 文章目录
  ShowCodeCopyButtons = true

  [params.homeInfoParams]
    Title = "欢迎来到我的个人网站"
    Content = "这里是我的项目展示、博客和简历空间"
```

更多配置可参考 PaperMod 官方文档。

---

## 五、注意事项

- **新增博客后**不需要修改任何列表页面，Hugo 会自动更新（`content/posts/` 下的 Markdown 文件会自动被发现）。
- **清理服务器旧文件**建议在首次部署前执行（见 `deploy.ps1` 或手动删除 `public/` 后重新构建）。
- 如遇到 `hugo` 命令找不到的问题，重启 VS Code、终端，或运行以下命令刷新 PATH：
  ```powershell
  $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
  ```

---

**最后更新**：2026-12-08

**维护提示**：日常工作主要集中在 `content/posts/` 和 `hugo.toml` 两个地方。

有任何问题（样式调整、功能增加、部署错误等），随时修改此文件或联系我。



