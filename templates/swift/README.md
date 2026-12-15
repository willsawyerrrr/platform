# Swift telemetry

OpenTelemetry logs and traces for iOS and macOS apps and their extensions, exported to the telemetry relay (`https://telemetry.willsawyerrrr.dev`), which forwards them to Grafana Cloud. Conventions: [`docs/telemetry.md`](../../docs/telemetry.md).

| File | Holds |
| --- | --- |
| `Telemetry.swift` | `Telemetry.bootstrap`, `bootstrapExtension`, `flush`, lifecycle flushing |
| `Log.swift` | `Log`: `os.Logger` plus OpenTelemetry log records |
| `Tracing.swift` | `Telemetry.withSpan`, `URLRequest.injectTraceContext()`, `URLSession.tracedData(for:)` |
| `TelemetryBuffer.swift` | App Group buffer extensions write and the host app uploads |

Requires Swift 6, iOS 18 or macOS 15. CI builds these files for iOS and macOS with extension-only APIs and warnings as errors (`tests/swift-template`).

## Adopt

1. Copy the four `.swift` files into the app, e.g. `App/Telemetry/` (not this README). Change them here, not in the copy.
2. Add the packages to `project.yml` and depend on them from every target that compiles the files:

   ```yaml
   packages:
     OpenTelemetryCore:
       url: https://github.com/open-telemetry/opentelemetry-swift-core
       from: 2.6.0
     OpenTelemetry:
       url: https://github.com/open-telemetry/opentelemetry-swift
       from: 2.6.0
   targets:
     App:
       dependencies:
         - package: OpenTelemetryCore
           products: [OpenTelemetryApi, OpenTelemetrySdk]
         - package: OpenTelemetry
           product: OpenTelemetryProtocolExporterHTTP
   ```

   In a `Package.swift` instead:

   ```swift
   dependencies: [
     .package(url: "https://github.com/open-telemetry/opentelemetry-swift-core.git", from: "2.6.0"),
     .package(url: "https://github.com/open-telemetry/opentelemetry-swift.git", from: "2.6.0"),
   ],
   targets: [
     .target(
       name: "App",
       dependencies: [
         .product(name: "OpenTelemetryApi", package: "opentelemetry-swift-core"),
         .product(name: "OpenTelemetrySdk", package: "opentelemetry-swift-core"),
         .product(name: "OpenTelemetryProtocolExporterHTTP", package: "opentelemetry-swift"),
       ]
     )
   ]
   ```

3. Optionally set the endpoint in the target's `info.properties`. It defaults to the relay; an empty string disables export, leaving `os.Logger` only:

   ```yaml
   info:
     properties:
       TelemetryEndpoint: https://telemetry.willsawyerrrr.dev
   ```

4. Bootstrap first thing in `App.init`, with the repo name as namespace (the relay accepts allow-listed namespaces only) and `ios` or `macos` as service:

   ```swift
   @main
   struct NestApp: App {
     init() {
       Telemetry.bootstrap(namespace: "nest", service: "ios")
     }
   }
   ```

   Records are batched and flushed when the app enters the background (iOS, inside a background task) and when it terminates (macOS). Call `Telemetry.flush()` (off the main thread) to flush at any other point.

## Use

```swift
Log.info("Synced", attributes: ["count": .int(items.count)])
Log.error("Sync failed", error: error)

let log = Log(category: "sync")  // `os.Logger` category and OpenTelemetry scope
log.warning("Retrying")

try await Telemetry.withSpan("sync") { span in
  span.setAttribute(key: "items", value: items.count)
  let (data, _) = try await URLSession.shared.tracedData(for: request)  // client span + `traceparent`
}
```

Logs inside `withSpan` carry its trace and span IDs; spans started inside it are its children. `request.injectTraceContext()` adds `traceparent` without a client span. Never log secrets, tokens, auth headers or personal data.

## Extensions

Extensions buffer records in their App Group instead of exporting; the host app uploads and clears the buffer at launch and on every return to the foreground.

1. Add an App Group (e.g. `group.dev.willsawyerrrr.nest`) to the app and the extension (`entitlements` → `com.apple.security.application-groups`).
2. Compile the same `.swift` files and package products in the extension target (`sources: [Widget, App/Telemetry]`). Host-only APIs are unavailable in extensions.
3. Bootstrap the extension, e.g. in its `WidgetBundle.init`, with its own service name:

   ```swift
   Telemetry.bootstrapExtension(appGroup: "group.dev.willsawyerrrr.nest", namespace: "nest", service: "ios-widget")
   ```

4. Pass the group to the host app's bootstrap:

   ```swift
   Telemetry.bootstrap(namespace: "nest", service: "ios", appGroup: "group.dev.willsawyerrrr.nest")
   ```

An empty `TelemetryEndpoint` in the extension's Info.plist stops it buffering. The buffer is capped at 1 MiB; records beyond that are dropped until the host app uploads.
