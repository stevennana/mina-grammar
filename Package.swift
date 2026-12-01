// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MinaGrammar",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "MinaGrammar", targets: ["MinaGrammarApp"])],
    targets: [
        .target(name: "Domain"),
        .target(name: "Application", dependencies: ["Domain"]),
        .target(name: "MacIntegration", dependencies: ["Application", "Domain"]),
        .target(name: "AIIntegration", dependencies: ["Application", "Domain"]),
        .target(name: "Presentation", dependencies: ["Application", "Domain"]),
        .executableTarget(name: "MinaGrammarApp", dependencies: ["Presentation", "MacIntegration", "AIIntegration", "Application", "Domain"]),
        .testTarget(name: "GrammarTests", dependencies: ["Domain", "Application", "AIIntegration", "MacIntegration", "MinaGrammarApp"])
    ], swiftLanguageModes: [.v5]
)
