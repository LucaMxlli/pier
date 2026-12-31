// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Pier",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Pier",
            path: "Sources/Pier",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedLibrary("sqlite3"),
                .linkedFramework("EventKit"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
