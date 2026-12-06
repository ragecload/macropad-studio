// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacroPadStudio",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "MacroPadStudio", path: "Sources/MacroPadStudio")
    ]
)
