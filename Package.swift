// swift-tools-version: 6.0
import PackageDescription
import CompilerPluginSupport

let package = Package(
    name: "MCPKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
        .visionOS(.v1)
    ],
    products: [
        .library(name: "MCPKit", targets: ["MCPKit"]),
        .library(name: "MCPKitHealth", targets: ["MCPKitHealth"]),
        .executable(name: "RunTests", targets: ["RunTests"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "600.0.0"),
    ],
    targets: [
        // Core framework
        .target(
            name: "MCPKit",
            dependencies: ["MCPKitMacros"]
        ),
        
        // Macro implementations
        .macro(
            name: "MCPKitMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ]
        ),
        
        // HealthKit tool pack
        .target(
            name: "MCPKitHealth",
            dependencies: ["MCPKit"]
        ),
        
        // Test runner executable
        .executableTarget(
            name: "RunTests",
            dependencies: ["MCPKit", "MCPKitHealth"]
        ),
        
        // Unit tests
        .testTarget(
            name: "MCPKitTests",
            dependencies: ["MCPKit", "MCPKitMacros", "MCPKitHealth"]
        ),
    ]
)
