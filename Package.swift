// swift-tools-version: 5.9
import PackageDescription

#if os(macOS)
let dependencies: [Package.Dependency] = [.package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.10.1")]
let appTargets: [Target] = [.executableTarget(name: "Portlane", dependencies: ["PortlaneCore", "CPortlaneSerial", .product(name: "SwiftTerm", package: "SwiftTerm")])]
let products: [Product] = [.executable(name: "Portlane", targets: ["Portlane"])]
#else
let dependencies: [Package.Dependency] = []
let appTargets: [Target] = []
let products: [Product] = []
#endif
let package = Package(name: "Portlane", platforms: [.macOS(.v14)], products: products, dependencies: dependencies, targets: [.target(name: "CPortlaneSerial"), .target(name: "CPortlaneVault"), .target(name: "PortlaneCore", dependencies: ["CPortlaneSerial", "CPortlaneVault"]), .testTarget(name: "PortlaneCoreTests", dependencies: ["PortlaneCore"])] + appTargets)
