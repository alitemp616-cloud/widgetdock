// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WidgetDock",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "WidgetDock", path: "Sources/WidgetDock")]
)
