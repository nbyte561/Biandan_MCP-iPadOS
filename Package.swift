// swift-tools-version:5.9
import PackageDescription
import Foundation

// GRDB 默认从 GitHub 拉取（from 6.29.3，与上游 macOS 版的 Package.resolved 一致）。
// 网络到不了 GitHub 时，可以先把 GRDB 克隆到同级目录：
//     git clone --depth 1 --branch v6.29.3 https://github.com/groue/GRDB.swift.git ../vendor/GRDB.swift
// 再带 BIANDAN_VENDOR_GRDB=1 构建；Tools 里的两个脚本会自动识别并设置这个变量。
let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let vendorPath = packageRoot.appendingPathComponent("../vendor/GRDB.swift").standardizedFileURL.path
let useVendoredGRDB = ProcessInfo.processInfo.environment["BIANDAN_VENDOR_GRDB"] == "1"
    && FileManager.default.fileExists(atPath: vendorPath)

let grdb: Package.Dependency = useVendoredGRDB
    ? .package(path: "../vendor/GRDB.swift")
    : .package(url: "https://github.com/groue/GRDB.swift.git", from: "6.29.3")

let package = Package(
    name: "BiandanPad",
    defaultLocalization: "zh-Hans",
    platforms: [.iOS(.v17)],
    products: [
        .executable(name: "BiandanPad", targets: ["BiandanPad"]),
    ],
    dependencies: [grdb],
    targets: [
        // 主 App 和实时活动扩展共用的数据契约（TaskActivityAttributes）。
        // 两边是独立进程，只能靠模块共享类型。
        .target(name: "BiandanLive", path: "Sources/BiandanLive"),
        .executableTarget(
            name: "BiandanPad",
            dependencies: [.product(name: "GRDB", package: "GRDB.swift"), "BiandanLive"],
            path: "Sources/BiandanPad"
        ),
        // 实时活动 / 小组件扩展。构建脚本会把它的可执行文件塞进 .app/PlugIns/*.appex。
        .executableTarget(
            name: "BiandanPadWidgets",
            dependencies: ["BiandanLive"],
            path: "Sources/BiandanPadWidgets",
            // Xcode 建 widget 扩展时会自动带这两个开关；手写 appex 不带的话，
            // ExtensionFoundation 启动时会认为「这个二进制不是扩展」，直接 SIGTRAP。
            //   -application-extension        编译期：只允许扩展安全 API
            //   -Xlinker -application_extension 链接期：给 Mach-O 打上 APP_EXTENSION_SAFE 标志
            swiftSettings: [.unsafeFlags(["-application-extension",
                                          "-Xlinker", "-application_extension"])]
        ),
    ]
)
