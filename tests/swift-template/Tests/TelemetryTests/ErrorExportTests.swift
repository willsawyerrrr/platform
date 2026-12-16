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

  @Test func spanRecordsExportDescriptionOnly() throws {
    let recorder = SpanRecorder.shared
    let name = "test.\(UUID().uuidString)"
    var thrown: (any Error)?
    do {
      try Telemetry.withSpan(name) { _ in throw partialFailure() }
    } catch {
      thrown = error
    }
    let span = try #require(recorder.span(named: name))
    let exported = "\(span.status) \(span.events.map(\.attributes)) \(span.attributes)"
    #expect(!exported.contains("reading-"))
    #expect(span.status == .error(description: "CKError 2 partialFailure {CKError 11 unknownItem ×2}"))
    let event = try #require(span.events.first { $0.name == "exception" })
    #expect(event.attributes["exception.message"] == .string("CKError 2 partialFailure {CKError 11 unknownItem ×2}"))
    #expect((thrown as? CKError)?.partialErrorsByItemID?.count == 2)
  }
}
