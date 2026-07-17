// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CoreMeter",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "CoreMeterCore", targets: ["CoreMeterCore"]),
        .executable(name: "CoreMeter", targets: ["CoreMeter"]),
        .executable(name: "CoreMeterDiagnostics", targets: ["CoreMeterDiagnostics"]),
        .executable(name: "CoreMeterSelfTests", targets: ["CoreMeterSelfTests"])
    ],
    targets: [
        .target(
            name: "CoreMeterCore",
            linkerSettings: [
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "CoreMeter",
            dependencies: ["CoreMeterCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .executableTarget(
            name: "CoreMeterDiagnostics",
            dependencies: ["CoreMeterCore"]
        ),
        .executableTarget(
            name: "CoreMeterSelfTests",
            dependencies: ["CoreMeterCore"]
        )
    ],
    swiftLanguageModes: [.v5]
)
