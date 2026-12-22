// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PersonalFinance",
    platforms: [.macOS(.v26)],
    dependencies: [.package(path: "../FinanceKit")],
    targets: [
        .executableTarget(name: "PersonalFinance", dependencies: ["FinanceKit"]),
        .testTarget(name: "PersonalFinanceTests", dependencies: ["PersonalFinance", "FinanceKit"]),
    ]
)
