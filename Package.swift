// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "DesktopAuthenticator",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "AuthenticatorCore"),
        .executableTarget(
            name: "DesktopAuthenticator",
            dependencies: ["AuthenticatorCore"]
        ),
        .testTarget(
            name: "AuthenticatorCoreTests",
            dependencies: ["AuthenticatorCore"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
