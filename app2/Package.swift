// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Planner",
    platforms: [
        .iOS(.v17),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "PlannerCore",
            targets: ["PlannerCore"]
        )
    ],
    targets: [
        .target(
            name: "PlannerCore"
        ),
        .testTarget(
            name: "PlannerCoreTests",
            dependencies: ["PlannerCore"]
        )
    ]
)
