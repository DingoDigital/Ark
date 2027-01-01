// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "sound_code",
    platforms: [.iOS("13.0")],
    products: [.library(name: "sound-code", targets: ["sound_code"])],
    dependencies: [.package(name: "FlutterFramework", path: "../FlutterFramework")],
    targets: [.target(name: "sound_code", dependencies: [.product(name: "FlutterFramework", package: "FlutterFramework")])]
)
