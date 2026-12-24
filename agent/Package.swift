// swift-tools-version:5.9
import PackageDescription

// RitmoCore builds and is tested on Linux and macOS. RitmoAgent is macOS only.
var targets: [Target] = [
    .systemLibrary(name: "CSQLite"),
    .target(name: "RitmoCore", dependencies: ["CSQLite"]),
    .testTarget(name: "RitmoCoreTests", dependencies: ["RitmoCore", "CSQLite"]),
]
#if os(macOS)
targets.append(.executableTarget(name: "RitmoAgent", dependencies: ["RitmoCore"]))
#endif

let package = Package(name: "Ritmo", platforms: [.macOS(.v13)], targets: targets)
