// swift-tools-version:6.0
import PackageDescription

// Builds `templates/swift` as an app would, so CI catches compile errors and warnings, and tests it.
let package = Package(
  name: "SwiftTemplate",
  platforms: [.iOS(.v18), .macOS(.v15)],
  products: [.library(name: "Telemetry", targets: ["Telemetry"])],
  dependencies: [
    .package(url: "https://github.com/open-telemetry/opentelemetry-swift-core.git", from: "2.6.0"),
    .package(url: "https://github.com/open-telemetry/opentelemetry-swift.git", from: "2.6.0"),
  ],
  targets: [
    .target(
      name: "Telemetry",
      dependencies: [
        .product(name: "OpenTelemetryApi", package: "opentelemetry-swift-core"),
        .product(name: "OpenTelemetrySdk", package: "opentelemetry-swift-core"),
        .product(name: "OpenTelemetryProtocolExporterHTTP", package: "opentelemetry-swift"),
      ],
      exclude: ["README.md"],
      swiftSettings: [.swiftLanguageMode(.v6), .unsafeFlags(["-warnings-as-errors"])]
    ),
    .testTarget(
      name: "TelemetryTests",
      dependencies: ["Telemetry"],
      swiftSettings: [.swiftLanguageMode(.v6), .unsafeFlags(["-warnings-as-errors"])]
    ),
  ]
)
