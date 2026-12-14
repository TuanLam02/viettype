// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VietType",
    platforms: [.macOS(.v13)],
    targets: [
        // Bộ xử lý gõ Telex thuần Swift, không phụ thuộc macOS UI.
        .target(name: "VietEngine"),
        // App chạy ngầm trên thanh menu, bắt phím và thêm dấu tiếng Việt.
        .executableTarget(name: "VietType", dependencies: ["VietEngine"]),
        // Bộ kiểm thử engine (chạy được khi chỉ có Command Line Tools).
        .executableTarget(name: "EngineChecks", dependencies: ["VietEngine"]),
    ]
)
