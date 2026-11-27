# 上传 GitHub

## 上传前确认

使用本次整理后的项目目录，不要拿旧实验版目录直接上传。项目不应包含：

- `credential.xml`、`settings.json`、`auth-paused.txt`、任何日志；
- 自己的账号密码、完整网络报告、个人信息截图；
- `window-fix-backup-*` 或安装后的私人数据。

`.gitignore` 已排除这些运行文件，但 **网页拖拽上传不会自动遵守本地 `.gitignore`**，必须自己检查；Git 已经跟踪过的文件也不会因添加 `.gitignore` 自动消失。

本项目的源码许可暂定 MIT。发布前请阅读 `LICENSE`，确认这是你愿意使用的开源许可。仓库说明中请保持“非官方工具”的表述。

## 方法一：GitHub 网页上传

1. 登录 [GitHub](https://github.com/)，点击右上角 `+` → `New repository`。
2. 仓库名可用 `buaa-autologin-windows`，描述可填“北航校园网 Windows 自动认证工具，支持登录自启与可配置定时检查”。
3. 选择 Public 或 Private。可勾选创建一个初始 README；不要添加另一份许可证。
4. 创建仓库后点击 `Add file` → `Upload files`。
5. 将本项目**目录内的文件和子目录**拖入，不要把项目外层文件夹或 zip 本身作为源码上传。确认 `.gitignore`、`.gitattributes`、`.github/workflows/test.yml` 也上传了；资源管理器可能隐藏以点开头的文件或目录。
6. 点击 `Commit changes`。
7. 打开仓库首页，检查 README 显示正常。打开 `Actions`，查看测试结果；如未上传 workflow，请补传。

网页上传整个文件夹不方便时，使用下面的 Git 方法。不要提交真实凭据来测试 CI。

## 方法二：使用 Git（推荐）

先在 GitHub 创建一个**空仓库**，不自动添加 README、许可证或 .gitignore，避免首次推送产生冲突。

安装 [Git for Windows](https://git-scm.com/download/win)。在解压后的项目根目录打开 PowerShell，执行：

```powershell
git init
git branch -M main
git add .
git status
git diff --cached --stat
```

检查暂存列表只有项目源码、说明、测试和工作流，没有私人文件。然后执行：

```powershell
git commit -m "Initial release: configurable BUAA auto login"
git remote add origin https://github.com/YOUR_USERNAME/buaa-autologin-windows.git
git push -u origin main
```

把 `YOUR_USERNAME` 替换为自己的 GitHub 用户名。如果使用了其他仓库名，也相应替换。首次推送按 Git Credential Manager 的提示用浏览器登录 GitHub，不要在聊天或脚本里填写令牌。

如果 Git 提示缺少提交作者信息，请设置你愿意公开的名字和邮箱；也可使用 GitHub 设置中提供的 `noreply` 邮箱：

```powershell
git config user.name "Your Name"
git config user.email "YOUR_GITHUB_NOREPLY_EMAIL"
```

设置后重新执行 commit 和 push。如果 origin 已存在，先运行 `git remote -v` 确认目的地，再决定是否修改，不要盲目覆盖其他仓库地址。

## 发布可下载版本

1. 确认 GitHub Actions 测试通过，并在自己的 Windows 上做一次实际安装与认证验证。
2. 在仓库 `Releases` → `Draft a new release`，创建如 `v0.1.0` 的标签。
3. 填写功能、已知限制和测试环境。GitHub 自动生成源码 zip；也可以附加仅含干净源码的发行包。
4. 不要将个人使用后的目录直接压缩为发行包。

## 后续更新

```powershell
git add .
git diff --cached --stat
git commit -m "Describe your change"
git push
```

如果误上传凭据，删除当前文件不能抹除 Git 历史。应先更改校园网密码，再清理历史和已发布附件；不要继续使用泄露的密码。
