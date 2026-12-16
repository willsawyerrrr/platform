# Swift telemetry

OpenTelemetry logs, traces and MetricKit crash reports for iOS and macOS apps and their extensions, exported to the telemetry relay (`https://telemetry.willsawyerrrr.dev`), which forwards them to Grafana Cloud. Conventions: [`docs/telemetry.md`](../../docs/telemetry.md).

| File | Holds |
| --- | --- |
| `Telemetry.swift` | `Telemetry.bootstrap`, `bootstrapExtension`, `flush`, lifecycle flushing |
| `Log.swift` | `Log`: `os.Logger` plus OpenTelemetry log records; `SafelyDescribedError` and the scrubbed `exportDescription` |
| `Tracing.swift` | `Telemetry.withSpan`, `URLRequest.injectTraceContext()`, `URLSession.tracedData(for:)` |
| `TelemetryBuffer.swift` | App Group buffer extensions write and the host app uploads |
| `CrashReporting.swift` | MetricKit crash, hang and resource diagnostics as log records |

Requires Swift 6, iOS 18 or macOS 15. CI builds these files for iOS and macOS with extension-only APIs and warnings as errors, and tests the MetricKit mapping on macOS (`tests/swift-template`).

## Adopt

1. Copy the five `.swift` files into the app, e.g. `App/Telemetry/` (not this README). Change them here, not in the copy.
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

### Errors

An error passed to `Log.error`/`Log.fault` or thrown out of `withSpan` is exported as its `exportDescription` only (`exception.message`, the span's status and its `exception` event), never its description, `localizedDescription` or `userInfo`, which can hold record IDs, personal data, URLs with tokens or server messages:

| Error | Exported |
| --- | --- |
| `CKError` | Code and name; a partial failure's partial errors counted by code, never their item IDs: `CKError 2 partialFailure {CKError 11 unknownItem ×2}` |
| `SafelyDescribedError` | Its `safeDescription` |
| Anything else | `<domain> <code>`, e.g. `NSURLErrorDomain -1009` |

`exception.type` is the error's type, also for an error bridged to `NSError`: the Swift type for a known Apple domain (`CKError`, `URLError`, `CocoaError`, `POSIXError`, `HKError`, `CBError`, `CBATTError`), the domain for any other `NSError`, else the Swift type name (e.g. `MyApp.SyncError`). A failed span also sets `error.type`, low-cardinality and never the error's text:

| Error | `error.type` |
| --- | --- |
| `CKError` | Type and code name: `CKError.partialFailure` |
| Other `NSError`, or a known Apple domain | `exception.type` and code: `URLError -1009`, `com.example.sdk 3` |
| Anything else, including `SafelyDescribedError` | `exception.type` |

`tracedData(for:)` sets `error.type` to the status code (e.g. `503`) on a 5xx response.

To export more for an error type, conform it to `SafelyDescribedError` with text that never holds personal data, identifiers, URLs, tokens or server messages:

```swift
extension SyncError: SafelyDescribedError {
  var safeDescription: String { "sync failed: \(stage)" }
}
```

## Crash reporting

`Telemetry.bootstrap` subscribes to MetricKit (`MetricKit` is a system framework, linked automatically on import), so the host app reports with no further code; extensions do not report. MetricKit delivers diagnostics in the background, usually at the next launch; each becomes one log record, flushed straight away, in scope `metrickit`, timestamped with the end of the payload's time range:

| `event.name` | Severity | Diagnostic |
| --- | --- | --- |
| `app.crash` | `FATAL` | Crash |
| `app.hang` | `ERROR` | Main-thread hang |
| `app.cpu_exception` | `WARN` | CPU limit exceeded |
| `app.disk_write_exception` | `WARN` | Disk-write limit exceeded |
| `app.launch` | `WARN` | Slow launch (iOS 16+) |

Attributes:

| Attribute | Value |
| --- | --- |
| `metrickit.diagnostic.type` | `crash`, `hang`, `cpu_exception`, `disk_write_exception` or `app_launch` |
| `service.version` | The build that produced the diagnostic, `version (build)`; the resource's `service.version` is the reporting build |
| `os.name`, `os.version`, `os.build_id` | The OS the diagnostic came from |
| `device.model.identifier`, `host.arch` | e.g. `iPhone17,1`, `arm64e` |
| `exception.type` | The Objective-C exception name, else Mach exception and signal, e.g. `EXC_BAD_ACCESS (SIGSEGV)` |
| `exception.message` | The Objective-C exception's format string (never its arguments), else the termination reason, else the exception code |
| `exception.stacktrace` | The call stack tree, truncated to 32 KiB |
| `app.crash.id` | Crashes: a hash identifying the diagnostic |
| `app.hang.duration` | Hangs: seconds |
| `metrickit.cpu.total_time`, `metrickit.cpu.total_sampled_time`, `metrickit.disk.writes_caused`, `metrickit.launch.duration` | MetricKit's measurement, as text |

Each diagnostic is reported once: reported IDs are kept in `UserDefaults` (`Telemetry.reportedDiagnostics`), so payloads MetricKit delivers again, or returns from `pastDiagnosticPayloads` at launch, are skipped. Nothing identifies the user.

### Symbolicate

Stack traces are unsymbolicated. Each line is a frame, attributed (crashed or hanging) thread first:

```text
depth binaryName binaryUUID offsetIntoBinaryTextSegment address [(N samples)]
```

Depth 0 is the innermost frame; a depth at or below the line before starts a sibling branch (hang and resource trees merge samples). To symbolicate an app frame, find the dSYM whose UUID matches `binaryUUID` (Xcode Organizer → the archive → Show in Finder → `dSYMs/`, or App Store Connect → TestFlight → the build → Download dSYM; `dwarfdump --uuid App.dSYM` lists UUIDs) and pass the load address (`address` − `offsetIntoBinaryTextSegment`) and `address`:

```sh
atos -arch arm64 -o App.dSYM/Contents/Resources/DWARF/App -l 0x100000000 0x100012345
```

System frames need the matching OS's symbols (Xcode → Window → Devices and Simulators fetches them for connected devices).

### Test

Run the app from Xcode on a device (MetricKit does not deliver in the Simulator), then Debug → Simulate MetricKit Payloads. Records appear in Loki with `{service_namespace="<repo>"} | event_name="app.crash"`.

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
