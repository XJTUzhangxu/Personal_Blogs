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

### 2. 设置 Hugo 环境变量（推荐方法，已验证有效）

**每次打开新终端/VS Code 时，运行以下一行命令刷新完整 PATH 并设置环境变量**（解决 WinGet 路径动态变化问题，比手动添加更可靠）：

```powershell
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User"); $env:HUGO_ENV = "development"; hugo version
```

- 这会立即让 `hugo` 可用，并设置 `HUGO_ENV=development`（本地开发默认）。
- **生产构建时**改成：`$env:HUGO_ENV = "production"`
- 如果想永久避免重复输入，可将此命令添加到 PowerShell  profile（`notepad $PROFILE`）或 VS Code terminal settings。

（原手动 GUI 添加 Path 的方法已移除，因为 WinGet 路径含版本号，容易过时。）

### 3. 本地预览

```powershell
# 刷新 PATH + 开发环境后运行（复制上面一行再执行此命令）
hugo server -D
```

然后浏览器打开 `http://localhost:1313` 即可看到效果（修改文件后自动刷新）。**注意**：新增 shortcode（如 `algorithm`）、修改 `layouts/list.html` 或 CSS 后，**必须重启 server**（Ctrl+C 后重新运行）才能生效。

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

3. **`layouts/list.html`**
   - 修改博客列表排序逻辑、高亮、箭头（当前已优化，支持本地/远端一致）

4. **`assets/css/extended.css`**（或 `assets/css/extended/custom.css`）
   - 修改网站整体样式、颜色、布局
   - 可覆盖 PaperMod 默认样式

5. **`content/resume.md`**
   - 修改简历内容

6. **`static/images/`**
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
# 始终先刷新 PATH + 开发环境（复制粘贴）
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User"); $env:HUGO_ENV = "development"; hugo server -D
```

### 3. 生成静态文件（生产环境）

```powershell
# 刷新 PATH + 生产环境（推荐带 --buildDrafts 以包含草稿文章）
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User"); $env:HUGO_ENV = "production"; hugo --minify --buildDrafts --cleanDestinationDir
```

生成的文件在 `public/` 目录（已压缩优化）。

### 4. 部署到服务器

使用一键脚本（**强烈推荐**，内部已包含 PATH 刷新 + 生产环境变量 + 清理旧 `/posts/` 等文件，确保 list.html 更新生效）：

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

- **新增博客后**不需要修改列表页面（`layouts/list.html` 已处理日期/标题排序、高亮和箭头，Hugo 自动更新 `content/posts/` 下的 Markdown）。
- 修改 `layouts/list.html` 后**必须重新构建并部署**（`deploy.ps1` 会清理旧文件确保生效）。
- **Hugo 命令问题**：始终先运行 PATH 刷新命令（`$env:Path = ...`），此方法已验证在本地和部署环境中成功。
- **清理服务器旧文件**：`deploy.ps1` 已自动处理（包括 `/posts/` 和 JS/CSS 缓存）。
- 生产构建始终使用 `HUGO_ENV=production` + `--buildDrafts` 以包含所有文章。

---

**最后更新**：2026-12-10

**维护提示**：日常工作主要集中在 `content/posts/`、`layouts/list.html` 和 `hugo.toml`。排序功能现已修复（远端刷新后点击也能正常高亮+显示箭头+排序）。

有任何问题（样式调整、功能增加、部署错误等），随时修改此文件或联系我。



