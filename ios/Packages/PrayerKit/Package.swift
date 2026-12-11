// swift-tools-version: 5.10
// PrayerKit: platform-independent engines (prayer times, Hijri calendar, Qibla,
// Arabic search normalization, zakat, notification planning).
// Foundation only, no third-party dependencies, so it can be unit-tested on any
// platform and shared by the iPhone app, widgets, App Intents and the Watch app.
import PackageDescription

let package = Package(
    name: "PrayerKit",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v17),
        .watchOS(.v10),
        .macOS(.v14)
    ],
    products: [
        .library(name: "PrayerKit", targets: ["PrayerKit"])
    ],
    targets: [
        .target(name: "PrayerKit", path: "Sources/PrayerKit"),
        .testTarget(name: "PrayerKitTests", dependencies: ["PrayerKit"], path: "Tests/PrayerKitTests")
    ]
)
