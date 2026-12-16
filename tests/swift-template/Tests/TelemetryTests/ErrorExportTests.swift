import CloudKit
import Foundation
import OpenTelemetryApi
import OpenTelemetrySdk
import Testing

@testable import Telemetry

private let recordName = "reading-1-1765432100-364"

/// A `CKError.partialFailure` whose partial errors are keyed by record IDs, as CloudKit returns them.
private func partialFailure() -> CKError {
  let zone = CKRecordZone.ID(zoneName: "Household")
  let failures: [CKRecord.ID: any Error] = [
    CKRecord.ID(recordName: recordName, zoneID: zone): CKError(.unknownItem),
    CKRecord.ID(recordName: "reading-2-1765432200-371", zoneID: zone): CKError(.unknownItem),
  ]
  return CKError(.partialFailure, userInfo: [CKPartialErrorsByItemIDKey: failures])
}

private struct SyncError: SafelyDescribedError {
  let path: String
  var safeDescription: String { "sync failed" }
}

private enum LocalError: Error {
  case missing(String)
}

/// Collects every ended span; registered once as the global tracer provider's only processor.
private final class SpanRecorder: SpanProcessor, @unchecked Sendable {
  static let shared: SpanRecorder = {
    let recorder = SpanRecorder()
    OpenTelemetry.registerTracerProvider(tracerProvider: TracerProviderBuilder().add(spanProcessor: recorder).build())
    return recorder
  }()

  private let lock = NSLock()
  private var ended: [SpanData] = []
  let isStartRequired = false
  let isEndRequired = true

  func onStart(parentContext: SpanContext?, span: ReadableSpan) {}
  func onEnd(span: ReadableSpan) { lock.withLock { ended.append(span.toSpanData()) } }
  func shutdown(explicitTimeout: TimeInterval?) {}
  func forceFlush(timeout: TimeInterval?) {}

  func span(named name: String) -> SpanData? {
    lock.withLock { ended.last { $0.name == name } }
  }
}

@Suite struct ErrorExportTests {
  @Test func cloudKitErrorExportsCodesNeverRecordNames() {
    let error = partialFailure()
    #expect(String(describing: error).contains(recordName))
    #expect(error.exportDescription == "CKError 2 partialFailure {CKError 11 unknownItem ×2}")
    #expect(CKError(.requestRateLimited).exportDescription == "CKError 7 requestRateLimited")
  }

  @Test func otherErrorsExportDomainAndCodeOnly() {
    let error = NSError(domain: "com.apple.healthkit", code: 5, userInfo: [NSLocalizedDescriptionKey: "36.4 °C"])
    #expect(error.exportDescription == "com.apple.healthkit 5")
    #expect(!LocalError.missing("/Users/someone").exportDescription.contains("someone"))
  }

  @Test func safelyDescribedErrorExportsItsDescription() {
    #expect(SyncError(path: "/Users/someone").exportDescription == "sync failed")
  }

  @Test func logExceptionAttributesCarryExportDescription() {
    let attributes = Log.exceptionAttributes(partialFailure())
    #expect(attributes["exception.message"] == .string("CKError 2 partialFailure {CKError 11 unknownItem ×2}"))
    #expect(Log.exceptionAttributes(nil).isEmpty)
  }

  @Test func bridgedErrorsExportTheirSwiftTypeOrDomain() {
    let cases: [(error: any Error, type: String, errorType: String)] = [
      (CKError(.unknownItem), "CKError", "CKError.unknownItem"),
      (NSError(domain: CKErrorDomain, code: 2), "CKError", "CKError.partialFailure"),
      (URLError(.notConnectedToInternet), "URLError", "URLError -1009"),
      (NSError(domain: NSURLErrorDomain, code: -1009), "URLError", "URLError -1009"),
      (NSError(domain: NSCocoaErrorDomain, code: 4), "CocoaError", "CocoaError 4"),
      (NSError(domain: "com.apple.healthkit", code: 5), "HKError", "HKError 5"),
      (NSError(domain: "CBErrorDomain", code: 6), "CBError", "CBError 6"),
      (NSError(domain: "CBATTErrorDomain", code: 3), "CBATTError", "CBATTError 3"),
      (NSError(domain: "com.example.sdk", code: 3), "com.example.sdk", "com.example.sdk 3"),
    ]
    for (error, type, errorType) in cases {
      #expect(error.exportType == type)
      #expect(error.exportErrorType == errorType)
    }
  }

  @Test func swiftErrorsExportTheirTypeName() {
    #expect(LocalError.missing("/Users/someone").exportType == String(reflecting: LocalError.self))
    #expect(LocalError.missing("/Users/someone").exportErrorType == String(reflecting: LocalError.self))
    #expect(SyncError(path: "/Users/someone").exportErrorType == String(reflecting: SyncError.self))
  }

  @Test func spanRecordsExportDescriptionOnly() throws {
    var thrown: (any Error)?
    let span = try failedSpan { thrown = $0 }
    let exported = "\(span.status) \(span.events.map(\.attributes)) \(span.attributes)"
    #expect(!exported.contains("reading-"))
    #expect(span.status == .error(description: "CKError 2 partialFailure {CKError 11 unknownItem ×2}"))
    let event = try #require(span.events.first { $0.name == "exception" })
    #expect(event.attributes["exception.message"] == .string("CKError 2 partialFailure {CKError 11 unknownItem ×2}"))
    #expect((thrown as? CKError)?.partialErrorsByItemID?.count == 2)
  }

  @Test func failedSpanSetsErrorType() throws {
    let span = try failedSpan()
    #expect(span.attributes["error.type"] == .string("CKError.partialFailure"))
    let event = try #require(span.events.first { $0.name == "exception" })
    #expect(event.attributes["exception.type"] == .string("CKError"))

    let bridged = try failedSpan(throwing: NSError(domain: "com.apple.healthkit", code: 5))
    #expect(bridged.attributes["error.type"] == .string("HKError 5"))
    let bridgedEvent = try #require(bridged.events.first { $0.name == "exception" })
    #expect(bridgedEvent.attributes["exception.type"] == .string("HKError"))
  }

  /// The ended span of a `withSpan` that throws `error`, passing the rethrown error to `caught`.
  private func failedSpan(
    throwing error: any Error = partialFailure(),
    caught: (any Error) -> Void = { _ in }
  ) throws -> SpanData {
    let recorder = SpanRecorder.shared
    let name = "test.\(UUID().uuidString)"
    do {
      try Telemetry.withSpan(name) { _ in throw error }
    } catch {
      caught(error)
    }
    return try #require(recorder.span(named: name))
  }
}
