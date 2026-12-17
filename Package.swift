// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BoFit",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "BoFitCore", targets: ["BoFitCore"])],
    targets: [
        .target(
            name: "BoFitWeeklyWidgetData",
            path: "Shared",
            exclude: ["BoFitPalette.swift", "WorkoutActivityAttributes.swift", "WeeklyWidgetStorage.swift"],
            sources: ["WeeklyWidgetData.swift", "WeightUnit.swift"]
        ),
        .target(name: "BoFitCore", dependencies: ["BoFitWeeklyWidgetData"], path: "Core"),
        .testTarget(name: "CoreTests", dependencies: ["BoFitCore", "BoFitWeeklyWidgetData"], path: "Tests/CoreTests")
    ]
)
