// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "carelesswhisper",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "Core", targets: ["Core"]),
        .library(name: "ASRClient", targets: ["ASRClient"]),
        .library(name: "Pipeline", targets: ["Pipeline"]),
        .library(name: "Connectors", targets: ["Connectors"]),
        .library(name: "Providers", targets: ["Providers"]),
        .library(name: "MeetingIntel", targets: ["MeetingIntel"]),
        .library(name: "Orchestration", targets: ["Orchestration"]),
        .executable(name: "carelesswhisper", targets: ["CarelessWhisperCLI"]),
        .executable(name: "carelesswhisper-app", targets: ["CarelessWhisperApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "0.9.4"),
        .package(url: "https://github.com/FluidInference/FluidAudio.git", revision: "47552dde26f79b880efff2f23ad4dab55aa914ca")
    ],
    targets: [
        .target(name: "Core"),
        .target(
            name: "ASRClient",
            dependencies: [
                "Core",
                .product(name: "WhisperKit", package: "WhisperKit"),
                .product(name: "FluidAudio", package: "FluidAudio")
            ]
        ),
        .target(
            name: "Pipeline",
            dependencies: ["Core"]
        ),
        .target(
            name: "Connectors",
            dependencies: ["Core"]
        ),
        .target(
            name: "Providers",
            dependencies: ["Core"]
        ),
        .target(
            name: "MeetingIntel",
            dependencies: ["Core", "Providers"]
        ),
        .target(
            name: "Orchestration",
            dependencies: ["Core", "ASRClient", "Pipeline", "MeetingIntel", "Connectors"]
        ),
        .executableTarget(
            name: "CarelessWhisperCLI",
            dependencies: ["Core", "Pipeline", "MeetingIntel"]
        ),
        .executableTarget(
            name: "CarelessWhisperApp",
            dependencies: ["Core", "ASRClient", "Pipeline", "MeetingIntel", "Providers", "Connectors"],
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .testTarget(
            name: "CoreTests",
            dependencies: ["Core", "CarelessWhisperApp"]
        ),
        .testTarget(
            name: "PipelineTests",
            dependencies: ["Core", "Pipeline"]
        ),
        .testTarget(
            name: "ConnectorsTests",
            dependencies: ["Core", "Connectors"]
        ),
        .testTarget(
            name: "MeetingIntelTests",
            dependencies: ["Core", "MeetingIntel", "Providers"]
        ),
        .testTarget(
            name: "ProvidersTests",
            dependencies: ["Core", "Providers"]
        ),
        .testTarget(
            name: "OrchestrationTests",
            dependencies: ["Core", "ASRClient", "Pipeline", "MeetingIntel", "Connectors", "Orchestration"]
        ),
        .testTarget(
            name: "ASRClientTests",
            dependencies: ["Core", "ASRClient"]
        )
    ]
)
