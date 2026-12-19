// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "PocketPalette", platforms: [.macOS(.v13)], targets: [
    .target(name: "PadMIDI", linkerSettings: [.linkedFramework("CoreMIDI"), .linkedFramework("CoreFoundation")]),
    .executableTarget(name: "PocketPalette", dependencies: ["PadMIDI"])
])
