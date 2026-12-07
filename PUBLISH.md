# 发布与分发指南（GitHub）

把 MacClip 放到 GitHub，既方便分发 DMG，也给 App 的「自动更新检测」提供一个固定地址。

---

## 0. 先设好 git 身份（只做一次）

```bash
git config --global user.name  "你的名字"
git config --global user.email "你的邮箱@example.com"
```

> 现在本机还没设过，不设的话 `git commit` 会报错。

---

## 1. 选一种认证方式（GitHub 早就不接受账号密码了）

### 方式 A：用 GitHub CLI（最省事，推荐）

```bash
brew install gh
gh auth login          # 选 GitHub.com → HTTPS → Login with a web browser
                       # 浏览器里输入一次性代码，点授权，完成
```

装完可以直接一条命令建仓并推送（见下面方式 A 的建仓）。

### 方式 B：网页建仓 + 个人访问令牌（PAT）

1. 浏览器打开 <https://github.com/settings/tokens> → **Generate new token (classic)**
2. Note 随便填（如 `macclip`），Expiration 选 90 days，勾选 **`repo`** 权限
3. 生成后**立刻复制保存**（只显示一次）
4. 推送时：用户名填 GitHub 用户名，**密码填这个 token**

### 方式 C：SSH 密钥

```bash
ssh-keygen -t ed25519 -C "你的邮箱@example.com"     # 一路回车
pbcopy < ~/.ssh/id_ed25519.pub                      # 复制公钥
# 打开 https://github.com/settings/keys → New SSH key → 粘贴 → Add
```

---

## 2. 创建仓库

### 方式 A：命令行一条龙（需先 `gh auth login`）

```bash
cd mac-clipboard
gh repo create macclip --public --source=. --remote=origin --push
```

完事，代码已推上去。

### 方式 B：网页点选

1. 打开 <https://github.com/new>
2. **Repository name** 填 `macclip`
3. 选 **Public**（免费仓库必须公开才不限流量；私有不影响，但 raw 链接需要登录才能访问）
4. **不要**勾选 “Add a README file” / “Add .gitignore” / “Choose a license”
   —— 本地已有仓库，勾了会造成首次推送冲突
5. 点 **Create repository**
6. 页面会显示推送命令，照着执行：

```bash
cd mac-clipboard
git remote add origin https://github.com/<你的用户名>/macclip.git
git branch -M main
git push -u origin main
```

> 推的是什么：只有源码（50 个文件，约 956 KB）。`.build/`、`build/`、`dist/` 已在 `.gitignore` 里排除，
> 不会把几百 MB 的构建产物推上去。

---

## 3. 放分发文件：DMG 进 Releases，清单进仓库

### 3.1 生成清单

```bash
./scripts/make-dmg.sh                       # 出 dist/MacClip-1.0-macOS15-universal.dmg
./scripts/make-manifest.sh "https://raw.githubusercontent.com/<你的用户名>/macclip/main" "更新说明"
# -> dist/manifest.json（自动带 version / size / sha256）
```

### 3.2 上传 DMG 到 Releases

1. 仓库页 → 右侧 **Releases** → **Create a new release**
2. **Choose a tag** 输入 `v1.0` → 点 “Create new tag”
3. Title 填 `MacClip 1.0`
4. 把 `dist/MacClip-1.0-macOS15-universal.dmg` 拖进 **Attach binaries**
5. **Publish release**
6. 右键复制 DMG 的下载链接，形如：
   `https://github.com/<用户名>/macclip/releases/download/v1.0/MacClip-1.0-macOS15-universal.dmg`
7. 把清单里的 `url` 改成这个地址

### 3.3 提交清单

```bash
# 编辑 dist/manifest.json 里的 url 后
cp dist/manifest.json ./manifest.json
git add manifest.json && git commit -m "更新清单 1.0" && git push
```

> `dist/` 在 `.gitignore` 里，所以把清单复制到仓库根目录再提交。

---

## 4. 更新源地址（已内置，无需配置）

App 里已经写死了清单地址，用户不用填任何东西：

```swift
// Sources/MacClip/Support/Preferences.swift
static let bakedUpdateFeedURL =
    "https://raw.githubusercontent.com/xiaozhu-cq/macclip/main/releases/manifest.json"
```

- 换仓库 / fork 时，只改这一行常量。
- 验证：设置页点「立即检查」，应提示「已是最新版本」。
- 以后想让某人立刻收到新版提示：把 `manifest.json` 的 `version` 改成更大的号（如 `1.1`）即可，
  App 每小时最多自动检查一次（24 小时限频）。

---

## 5. 以后发一个新版本（固定流程）

```bash
# 1. 改版本号
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString 1.1" Resources/Info.plist

# 2. 出包 + 清单
./scripts/make-dmg.sh
./scripts/make-manifest.sh "https://raw.githubusercontent.com/<你的用户名>/macclip/main" "1.1：修复 xxx"

# 3. 到 GitHub 建 v1.1 Release，上传新 DMG，把下载链接填进清单的 url

# 4. 提交清单
cp dist/manifest.json ./manifest.json
git add -A && git commit -m "1.1" && git push
```

对方打开 App → 菜单栏会出现「发现新版本 1.1 — 点击下载」。

---

## 备注

- **不要用私有仓库存 DMG**：raw/download 链接需要登录，App 里下载会失败。要么公开仓库，要么用对象存储。
- DMG 用 Releases 托管比放仓库里更好：raw 对二进制有大小和限流限制。
- 仓库里已经有 `.gitignore`，`git add -A` 是安全的，不会把 `.build/` 推上去。