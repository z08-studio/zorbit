// swift-tools-version: 6.0
import PackageDescription

// Swift 6.4.4 can hit a constant folder crash when specializing the graphics
// module across targets. Keep normal release optimization within each module.
#if compiler(>=6.4) && compiler(<6.5)
    let renderingFlags: [SwiftSetting] = [.unsafeFlags(["-disable-cmo"], .when(configuration: .release))]
#else
    let renderingFlags: [SwiftSetting] = []
#endif

let package = Package(
    name: "zOrbit",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "zOrbit", targets: ["zOrbit"]),
        .executable(name: "OrbitStudio", targets: ["OrbitStudio"]),
    ],
    targets: [
        .target(name: "OrbitCore", swiftSettings: renderingFlags),
        .target(
            name: "OrbitKit", dependencies: ["OrbitCore"],
            resources: [.copy("Resources/InkPaper.png"), .copy("Resources/Dawn.png")],
            swiftSettings: renderingFlags),
        .executableTarget(name: "zOrbit", dependencies: ["OrbitCore", "OrbitKit"]),
        .executableTarget(name: "OrbitStudio", dependencies: ["OrbitKit", "OrbitCore"]),
        .testTarget(name: "OrbitCoreTests", dependencies: ["OrbitCore"]),
        .testTarget(name: "OrbitKitTests", dependencies: ["OrbitKit", "OrbitCore"]),
    ]
)
