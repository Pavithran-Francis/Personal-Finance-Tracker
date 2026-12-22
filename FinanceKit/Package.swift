// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "FinanceKit",
    platforms: [.macOS(.v26), .iOS(.v26), .macCatalyst(.v26)],
    products: [.library(name: "FinanceKit", targets: ["FinanceKit"])],
    targets: [
        .target(name: "FinanceKit"),
        .testTarget(name: "FinanceKitTests", dependencies: ["FinanceKit"]),
    ]
)
