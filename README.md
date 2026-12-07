# MacClip

macOS 菜单栏剪贴板历史工具。后台记录你复制过的文本、图片和文件，按 **⌥⌘V** 在鼠标旁呼出一个玻璃面板，选中即粘贴回原来的应用。

- 常驻菜单栏，无 Dock 图标
- 数据全部保存在本机（SQLite + PNG 文件），不上传、不联网
- 界面为玻璃拟态：面板对背后窗口做真实模糊，配高光描边与柔和投影

## 界面预览

![MacClip 面板](docs-panel-preview.png)

> 截图为离屏渲染：面板背景的真实模糊（NSVisualEffectView）无法离屏呈现，实际运行时背后是桌面/其他窗口的实时模糊。

## 功能

| 功能 | 说明 |
|---|---|
| 历史记录 | 文本、图片、文件/文件夹路径；同内容重复复制只更新时间不重复占位 |
| 搜索 | 顶部搜索框，按正文/来源应用过滤（大小写与变音不敏感） |
| 类型筛选 | 全部 / 文本 / 图片 / 文件 |
| 置顶 | 置顶项永远排在最前，且不会被自动清理 |
| 即时粘贴 | 回车把内容写回剪贴板并（在授权后）直接粘贴到上一个应用 |
| 隐私过滤 | 带 `org.nspasteboard.ConcealedType` 等标记的内容（密码管理器）永不记录 |
| 容量控制 | 默认最多 500 条 / 30 天，可在设置中调整；孤儿图片文件会自动清理 |
| 开机启动 | 可选（`SMAppService`） |

## 分享给别人用

> 托管到 GitHub（含自动更新清单）的完整步骤见 **[PUBLISH.md](PUBLISH.md)**。

```bash
./scripts/make-dmg.sh
# -> dist/MacClip-1.0-macOS15-universal.dmg   (约 1.3 MB)
```

产物是 **通用二进制（Apple Silicon + Intel）**、**最低 macOS 15**，DMG 内含《第一次打开前请读我.txt》。

对方需要做两件事：

1. **放行 Gatekeeper**：本机没有 Apple 开发者证书，只能 ad-hoc 签名，对方首次打开会被拦。
   - 图形方式：双击 → 被拦后打开「系统设置 → 隐私与安全性」→ 页面下方「仍要打开」→ 输密码 → 再点一次「打开」；
   - 终端方式：`xattr -dr com.apple.quarantine /Applications/MacClip.app`
2. **授权辅助功能**（每台机器独立授权）：系统设置 → 隐私与安全性 → 辅助功能 → 打开 MacClip 开关。

> 想彻底免掉第一步（双击即开、无任何警告），需要 Apple Developer Program（99 美元/年）：
> 用 Developer ID 证书签名 + `notarytool` 公证 + `stapler` 装订。脚本已预留位置，把证书导入钥匙串后
> 改 `scripts/make-dmg.sh` 里的 `codesign` 身份并加公证步骤即可。

已知限制：ad-hoc 签名下，**每发布一个新版本，对方（和本机）都需要重新打开一次辅助功能开关**，因为授权绑定二进制哈希。

## 构建

需要 Xcode 26 及以上（Swift 6.3）。本项目是纯 SPM 工程，没有 `.xcodeproj`：

```bash
cd mac-clipboard
./scripts/build-app.sh release     # 编译 + 组装 MacClip.app + ad-hoc 签名
open build/MacClip.app             # 启动（菜单栏出现图标）
```

产物在 `build/MacClip.app`。签名是 **ad-hoc**（本机自用，未公证）；分发到其他机器需要自行签名与公证。

图标由脚本生成，可在改动后重新生成：

```bash
swift scripts/make-icon.swift      # 写入 Resources/AppIcon.icns
```

## Dock 图标与桌面小宠物

![小宠物三种状态](docs-pet-preview.png)

![应用图标](docs-icon-preview.png)

**Dock 图标**：应用常驻程序坞（也出现在 Cmd+Tab）。左键点击呼出剪贴板面板，右键有快捷菜单
（打开面板 / 显示或隐藏小宠物 / 暂停记录 / 设置 / 退出）。不想要的话在「设置 → 外观」里关掉「在 Dock 中显示」，就回到纯菜单栏形态。

**桌面小宠物**：一个软边发光的蓝色小生物，浮在普通窗口之上。

| 交互 | 行为 |
|---|---|
| 单击 | 呼出剪贴板面板 |
| 拖拽 | 移动位置，重启后保持 |
| 右键 | 打开面板 / 暂停记录 / 设置 / 隐藏宠物 / 退出 |
| 复制内容时 | 头顶弹出气泡（已复制文本 / 图片 / N 个文件）并轻跳一下 |

空闲时有呼吸起伏、随机眨眼和偶尔歪头动效。可在「设置 → 外观」调整大小（小/中/大）、重置位置或关闭。
宠物不抢键盘焦点，也不会进入全屏应用；拖到屏幕外的位置会在重启时自动拉回可见区域。

> 形象是原创卡通角色（用 SwiftUI 形状绘制，无外部图片素材），不使用真人肖像或第三方版权形象。

## 面板位置与拖动

剪贴板面板顶部有一条**细拖动条**（居中的小横杠），拖它就能移动面板：

- **默认位置**：屏幕居中（在鼠标所在那块屏的中心）；
- **记忆位置**：拖过之后会记住，下次呼出直接在原位打开；
- **越界保护**：如果保存的位置在任何屏幕之外（比如拔了显示器），自动回到居中；
- **重置**：设置 → 外观 → 「重置面板位置」。

## 首启动引导

第一次启动会自动弹出欢迎向导：说明「复制 → ⌥⌘V → 回车」三步用法，并就地显示辅助功能授权状态
（未授权时可点「去授权」，授权后该卡片会自动变成已就绪）。关闭后不再自动弹出，
菜单栏 →「欢迎向导…」可随时重看。

## 自动更新检测

没有签名做不了"静默自动安装"，所以这里做的是**自动检测 + 一键下载**：

- 设置 →「更新」里填一个 **JSON 清单地址**（也支持 `file://` 本地路径，方便自测）；
- App 每 24 小时自动检查一次；有新版本时菜单栏会变成「发现新版本 x.y.z — 点击下载」；
- 手动：菜单栏 →「检查更新…」或设置页「立即检查」，结果用弹窗/文字提示。
- 调试时可用环境变量 `MACCLIP_UPDATE_FEED=file:///tmp/m.json` 临时指向别的清单。

清单格式（放在任何静态托管上，比如 GitHub Raw、内网 HTTP、对象存储）：

```json
{
  "version": "1.1",
  "url": "https://example.com/MacClip-1.1-macOS15-universal.dmg",
  "notes": "修复 xxx，新增 yyy"
}
```

版本号按点分段数字比较（`1.10 > 1.9`），解析失败的片段按 0 处理，所以写错不会误判成"有新版"。

## 兼容性

| 项目 | 值 |
|---|---|
| 最低系统 | **macOS 15**（在本机 macOS 27 实测运行正常） |
| 架构 | **通用二进制**：Apple Silicon + Intel |
| 签名 | ad-hoc（无 Developer ID），首次打开需放行 Gatekeeper |

## 快捷键

| 按键 | 行为 |
|---|---|
| ⌥⌘V（可在设置中改为 ⌃⌘V / ⇧⌘V） | 呼出 / 收起面板 |
| ↑ / ↓ | 上下选择 |
| ↵ | 粘贴到上一个应用（未授权时仅复制） |
| ⌘↵ | 只复制回剪贴板，不自动粘贴 |
| ⌘1 – ⌘9 | 直接粘贴第 N 条 |
| ⌘P | 置顶 / 取消置顶 |
| ⌘⌫ | 删除选中项 |
| Esc | 关闭面板 |

## 辅助功能权限（自动粘贴）

「回车直接粘贴到另一个应用」需要模拟 ⌘V，这要求 **辅助功能** 授权：

1. 首次使用会提示；也可点面板底部「开启自动粘贴」或设置页的「打开系统设置授权」。
2. 在「系统设置 → 隐私与安全性 → 辅助功能」中勾选 **MacClip**。
3. 回到面板点「重新检查」即可生效，无需重启。

### 授权了却还是「未授权」？

按顺序排查：

1. **确认位置**：是「系统设置 → 隐私与安全性 → **辅助功能**」，不是「通用 → 登录项」。登录项只影响开机启动，和自动粘贴无关。
2. **确认开关是开的**：列表里 MacClip 右侧的开关必须是打开（蓝色/绿色）状态，只是出现在列表里不算授权。
3. **确认是当前这份构建**：授权绑定二进制的签名哈希（cdhash），重新构建后哈希变化，旧授权会静默失效——开关看着是开的，实际不生效。此时在设置页点「重置并重新授权」，再打开开关即可。
4. 仍未生效：退出 MacClip 再重新打开（少数情况下权限在进程启动时才被重新读取）。
5. **不要用终端直接跑二进制来判断授权**：从 shell 启动时 macOS 会把「责任进程」算成终端，`--ax-status` 会假阴性地报 `trusted=false`，而 App 从启动器正常打开时是生效的。判断是否真的没授权，请看 App 设置页里显示的状态（那是 App 自己进程内的判定）。

已验证可用的自动粘贴链路：`选中条目 → 写入剪贴板 → 激活上一个 App → 合成 ⌘V`，实测能把内容粘进 TextEdit。

App 设置页「自动粘贴（辅助功能权限）」下方会显示当前可执行文件路径与签名哈希，可用来和对勾选的那份对得上不上。命令行核对：

```bash
./build/MacClip.app/Contents/MacOS/MacClip --ax-status
# bundleId=com.local.macclip
# bundlePath=.../build/MacClip.app
# trusted=false            <- 授权成功后这里变 true
# cdhash=...
```

想彻底清掉失效记录（不影响其他 App）：

```bash
tccutil reset Accessibility com.local.macclip
```

> **重要**：本项目用 ad-hoc 签名，每次重新构建二进制，其代码哈希都会变化，macOS 会把授权视为新的 App。重新构建后需要：在辅助功能列表中移除旧的 MacClip 条目，再重新添加。想避免反复授权，就把 App 固定在同一个路径，尽量少重建。

未授权时功能不受影响——只是粘贴降级为「内容已复制到剪贴板，请按 ⌘V」，并会弹出提示。

## 数据位置

```
~/Library/Application Support/MacClip/
├── history.sqlite      # 历史记录（SQLite）
└── blobs/              # 图片，按 <sha256>.png 命名
```

- 文本与文件路径存在数据库里；图片二进制单独存 `blobs/`。
- 容量与天数上限、置顶标记都在设置里调整；置顶项豁免清理。
- 想彻底重置：退出 App 后删除该目录即可。

## 命令行工具

`clipcli` 与 App 共用同一个数据库，便于排查与自动化验收：

```bash
.build/release/clipcli list                 # 最近 20 条
.build/release/clipcli list --limit 100 --json
.build/release/clipcli stats                # 条目数 / 数据库大小 / 图片数
.build/release/clipcli add --text "手动插入"
.build/release/clipcli clear --keep-pinned
.build/release/clipcli prune --max-items 100 --max-age-days 7
.build/release/clipcli dir                  # 数据目录
```

## 隐私与安全

- 不联网，无遥测。
- 跳过被标记为私密/临时的剪贴板内容（`ConcealedType`、`TransientType`、1Password / KeeWeb 等标记）。
- App 自己写回剪贴板时会抑制重复采集，不会出现「粘贴后历史里又多一条」。
- 数据库中内容是明文；如涉及敏感数据，请自行加密磁盘（FileVault）。

## 架构

```
Sources/
├── ClipCore/          # 纯逻辑库：模型、SQLite 封装、剪贴板分类、写回、保留策略
│   ├── ClipItem.swift / ClipPayload.swift
│   ├── SQLiteDatabase.swift / ClipStore.swift / Retention.swift
│   ├── PasteboardClassifier.swift / PasteboardWatcher.swift / ClipboardWriter.swift
├── MacClip/           # SwiftUI + AppKit 应用
│   ├── MacClipApp.swift / AppDelegate.swift
│   ├── Panel/         # NSPanel、键盘路由、选择状态
│   ├── Views/         # 面板、行、设置、提示 HUD
│   ├── Services/      # ClipEngine（串行存储）、ClipService（主线程状态）、PasteCoordinator、HotkeyManager
│   └── Support/       # 设计 token、玻璃组件、格式化、快照工具
└── clipcli/           # 验收/排障 CLI
Tests/ClipCoreTests/   # 33 个 Swift Testing 用例
```

- **目录即真相**：不管 UI 怎么改，`history.sqlite` 是唯一数据源，`clipcli` 可直接校验。
- **线程模型**：`ClipEngine` 独占一条串行队列访问 SQLite，主线程只收结果，不阻塞 UI。
- **热键**：Carbon `RegisterEventHotKey`，不依赖辅助功能权限即可用。
- **UI 玻璃**：`NSVisualEffectView` 真模糊 + 自绘高光/描边/投影。刻意没有用 `.glassEffect` —— 该 API 在离屏渲染（本项目唯一的视觉验证手段）下会吞掉相邻内容，无法验证；自绘玻璃在任何渲染路径下表现一致。

## 已知限制

- 富文本只保留纯文本（复制网页内容会丢格式）。
- 不支持 iCloud 同步、多选批量操作、OCR、按 App 设置忽略名单。
- 面板固定为单行列表，不含预览大图（图片仅显示 34×30 缩略图）。
- 最低系统版本 **macOS 26**（项目用了 macOS 26 的窗口 API）。