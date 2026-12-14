# 在 Xcode 里开发 / 调试

仓库本身是纯 SwiftPM 包（`Package.swift` 一个可执行 target），命令行能编能跑，但 SwiftPM 的
`executableTarget` **不会**打成 `.app`，所以 Xcode 里按 ⌘R 装不进 iPad。要断点调试，用本机的
`BiandanPad.xcodeproj`。

## 打开哪个

```bash
open ~/dev/biandan_pad/BiandanPad/BiandanPad.xcodeproj   # 换成你的路径
```

- 三个 target，和 `Package.swift` 一一对应：
  | target | 类型 | 对应源码 | 说明 |
  |---|---|---|---|
  | `BiandanPad` | iOS App | `Sources/BiandanPad` | iOS 17.0、仅 iPad（`TARGETED_DEVICE_FAMILY = 2`） |
  | `BiandanLive` | 静态库 | `Sources/BiandanLive` | 主 App 和扩展共用的 `TaskActivityAttributes` / 锁屏卡片 |
  | `BiandanPadWidgets` | 实时活动扩展 | `Sources/BiandanPadWidgets` | 编成 `.appex` 塞进 App 的 `PlugIns/` |
  **漏掉 `BiandanLive` 的后果**：`AppModel.swift` 第 2 行 `import BiandanLive` 直接报
  `Unable to resolve module dependency: 'BiandanLive'`，整个构建一个错误就停 —— 和签名、设备无关。
  漏掉 `BiandanPadWidgets` 则能装上，但锁屏实时活动不显示。
- 三个目录都用 Xcode 16+ 的「同步文件夹」挂在各自 target 上，**新加文件自动入 target**，不用手动加。
- Info.plist 在 `Support/BiandanPad-Info.plist` 和 `Support/BiandanPadWidgets-Info.plist`，AppIcon 在
  `Support/Assets.xcassets`（浅色 + 深色两档）。App 那份里的 `NSSupportsLiveActivities` 不能删。
- GRDB 用本地包引用 `../vendor/GRDB.swift`，不联网、解析是秒级的。没有 vendor 目录时先：

  ```bash
  git clone --depth 1 --branch v6.29.3 https://github.com/groue/GRDB.swift.git ../vendor/GRDB.swift
  ```

> `.gitignore` 里忽略了 `*.xcodeproj/` 和 `vendor/`：这个工程是**本机开发用**，不随仓库分发。
> 没装 Xcode 工程的人按 README 的 SwiftPM 流程走即可。

## 跑起来

1. target → **Signing & Capabilities** 选自己的 Team，顺手把 Bundle Identifier 改成唯一的（例如 `com.你的名字.BiandanPad`）。
2. iPad 上开 **设置 → 隐私与安全性 → 开发者模式**，首次连线点「信任」。
3. 选设备 → ⌘R。

## 调试开关（环境变量）

在 Scheme → Run → Arguments → Environment Variables 里加：

| 变量 | 作用 |
|---|---|
| `BIANDAN_PAD_DEMO=1` | 跳过华为登录，直接进示例数据；退出在「设置 → 账户 → 退出示例模式」 |
| `BIANDAN_PAD_VIEW=list\|today\|quadrant\|calendar\|stats\|habits\|focus\|conflicts\|import\|inspector` | 启动后直接切到对应页面 |
| `BIANDAN_PAD_SHEET=settings\|newtask` | 启动后直接弹出设置 / 新建任务 |
| `BIANDAN_PAD_SIDEBAR=all` | 启动后强制展开侧栏，用来截竖屏的浮层侧栏 |
| `BIANDAN_PAD_SEARCH_STYLE=legacy` | 强制侧栏搜索框走 iPadOS 17 / 18 的 `UISearchBar` 外观，用来在新系统模拟器上检查旧分支的排版与托底 |
| `BIANDAN_PAD_SEARCH_DRAWER=open` | 启动时不把列表滚到账户卡片，停在搜索框上（默认会藏到账户卡片上面），用来截搜索框的图 |

截图和排查深色模式就靠这套开关：系统外观切深色 + `BIANDAN_PAD_VIEW` 逐个页面看。

## 与命令行构建的关系

`Tools/build_pad_app.sh`（模拟器 .app）和 `Tools/package_ipa.sh`（真机 .ipa）走的是
`swift build --triple ...` + 手工组装 Payload，和 Xcode 工程互不影响：改代码两边都生效，
只是 Xcode 会自带签名、调试器、预览和 Instruments。

## 常见报错

| 现象 | 原因 |
|---|---|
| `Unable to resolve module dependency: 'BiandanLive'`（报在 `AppModel.swift:2`） | 工程里没有 `BiandanLive` target，或者它的源码目录没挂到 target 上 |
| `Build Failed` 但 Navigate 里只有一两行提示 | 先看 Issue Navigator（⌘5）顶部那条 error，别只看文件列表旁的小角标 |
| 装上去了，但锁屏看不到实时活动 | 没有 `BiandanPadWidgets.appex`，或 App 的 Info.plist 缺 `NSSupportsLiveActivities` |
| `No profiles for 'ai.racore.BiandanPad.widgets' were found` | 扩展的 bundle id 必须挂在 App 的 id 下面，Signing 选同一个 Team 让它自动生成 |
| 真机装完打开闪退、扩展进程一直重启 | 扩展缺 `CFBundleSupportedPlatforms` / `MinimumOSVersion`（本工程已由 `INFOPLIST_FILE` 自动补） |

> 这套 `.xcodeproj` 只在开发机上存在（`.gitignore` 里忽略了 `*.xcodeproj/`），改代码/加目录后
> 记得顺手看它有没有跟上；新克隆仓库的人没有这个工程，按 README 的 SwiftPM 流程走。
