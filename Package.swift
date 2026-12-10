// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "VoiceRelay",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "voice-relay",
            path: "Sources/VoiceRelay",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
