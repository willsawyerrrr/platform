import Foundation
import OpenTelemetryApi
import Testing

@testable import Telemetry

// Shaped like `MXDiagnosticPayload.jsonRepresentation()` and Xcode's Debug → Simulate MetricKit Payloads.
private let payload = Data(
  """
  {
    "timeStampBegin": "2026-12-14 00:00:00",
    "timeStampEnd": "2026-12-14 23:59:00",
    "crashDiagnostics": [
      {
        "version": "1.0.0",
        "callStackTree": {
          "callStackPerThread": true,
          "callStacks": [
            {
              "threadAttributed": false,
              "callStackRootFrames": [
                {
                  "binaryUUID": "0D1C2B3A-4F5E-6D7C-8B9A-0F1E2D3C4B5A",
                  "offsetIntoBinaryTextSegment": 4096,
                  "sampleCount": 1,
                  "binaryName": "libsystem_kernel.dylib",
                  "address": 7020236800
                }
              ]
            },
            {
              "threadAttributed": true,
              "callStackRootFrames": [
                {
                  "binaryUUID": "70B89F27-1634-3580-A695-57CDB41D7743",
                  "offsetIntoBinaryTextSegment": 123,
                  "sampleCount": 1,
                  "binaryName": "Nest",
                  "address": 74565,
                  "subFrames": [
                    {
                      "binaryUUID": "70B89F27-1634-3580-A695-57CDB41D7743",
                      "offsetIntoBinaryTextSegment": 456,
                      "sampleCount": 1,
                      "binaryName": "Nest",
                      "address": 74898
                    }
                  ]
                }
              ]
            }
          ]
        },
        "diagnosticMetaData": {
          "appBuildVersion": "42",
          "appVersion": "1.2.0",
          "regionFormat": "AU",
          "exceptionType": 1,
          "osVersion": "iPhone OS 26.1 (23B85)",
          "deviceType": "iPhone17,1",
          "signal": 11,
          "exceptionCode": 0,
          "terminationReason": "Namespace SIGNAL, Code 11 Segmentation fault: 11",
          "virtualMemoryRegionInfo": "0 is not in any region.",
          "platformArchitecture": "arm64e",
          "isTestFlightApp": false,
          "lowPowerModeEnabled": false,
          "pid": 812
        }
      },
      {
        "version": "1.0.0",
        "callStackTree": { "callStackPerThread": true, "callStacks": [] },
        "diagnosticMetaData": {
          "appBuildVersion": "42",
          "appVersion": "1.2.0",
          "exceptionType": 10,
          "signal": 6,
          "exceptionCode": 0,
          "osVersion": "macOS 26.1 (25B78)",
          "deviceType": "Mac16,1",
          "platformArchitecture": "arm64",
          "objectiveCexceptionReason": {
            "composedMessage": "*** -[__NSArrayM objectAtIndex:]: index 5 beyond bounds [0 .. 2]",
            "formatString": "*** -[__NSArrayM objectAtIndex:]: index %lu beyond bounds [0 .. %lu]",
            "arguments": ["5", "2"],
            "exceptionType": "Unhandled",
            "className": "NSException",
            "exceptionName": "NSRangeException"
          }
        }
      }
    ],
    "hangDiagnostics": [
      {
        "version": "1.0.0",
        "callStackTree": {
          "callStackPerThread": false,
          "callStacks": [
            {
              "threadAttributed": true,
              "callStackRootFrames": [
                {
                  "binaryUUID": "70B89F27-1634-3580-A695-57CDB41D7743",
                  "offsetIntoBinaryTextSegment": 255,
                  "sampleCount": 20,
                  "binaryName": "Nest",
                  "address": 74697
                }
              ]
            }
          ]
        },
        "diagnosticMetaData": {
          "appBuildVersion": "41",
          "appVersion": "1.1.0",
          "osVersion": "iPhone OS 26.1 (23B85)",
          "deviceType": "iPhone17,1",
          "platformArchitecture": "arm64e",
          "hangDuration": "1,500 ms"
        }
      }
    ],
    "cpuExceptionDiagnostics": [
      {
        "version": "1.0.0",
        "callStackTree": { "callStackPerThread": false, "callStacks": [] },
        "diagnosticMetaData": {
          "appBuildVersion": "42", "appVersion": "1.2.0", "totalCPUTime": "90 sec", "totalSampledTime": "180 sec"
        }
      }
    ],
    "diskWriteExceptionDiagnostics": [
      {
        "version": "1.0.0",
        "callStackTree": { "callStackPerThread": false, "callStacks": [] },
        "diagnosticMetaData": { "appBuildVersion": "42", "appVersion": "1.2.0", "writesCaused": "2,147 MB" }
      }
    ],
    "appLaunchDiagnostics": [
      {
        "version": "1.0.0",
        "callStackTree": { "callStackPerThread": false, "callStacks": [] },
        "diagnosticMetaData": { "appBuildVersion": "42", "appVersion": "1.2.0", "launchDuration": "4 sec" }
      }
    ]
  }
  """.utf8
)

@Suite struct DiagnosticTests {
  let diagnostics = Diagnostic.all(in: payload)

  @Test func mapsEveryDiagnostic() {
    #expect(
      diagnostics.map(\.event) == [
        "app.crash", "app.crash", "app.hang", "app.cpu_exception", "app.disk_write_exception", "app.launch",
      ]
    )
    #expect(diagnostics.map(\.severity) == [.fatal, .fatal, .error, .warn, .warn, .warn])
    #expect(diagnostics.allSatisfy { $0.timestamp == Date(timeIntervalSince1970: 1_797_292_740) })
  }

  @Test func mapsSignalCrash() throws {
    let crash = try #require(diagnostics.first)
    #expect(crash.body == "App crashed: EXC_BAD_ACCESS (SIGSEGV)")
    #expect(
      crash.attributes == [
        "event.name": .string("app.crash"),
        "metrickit.diagnostic.type": .string("crash"),
        "app.crash.id": .string(crash.id),
        "service.version": .string("1.2.0 (42)"),
        "os.name": .string("iOS"),
        "os.version": .string("26.1"),
        "os.build_id": .string("23B85"),
        "device.model.identifier": .string("iPhone17,1"),
        "host.arch": .string("arm64e"),
        "exception.type": .string("EXC_BAD_ACCESS (SIGSEGV)"),
        "exception.message": .string("Namespace SIGNAL, Code 11 Segmentation fault: 11"),
        "exception.stacktrace": .string(
          """
          Thread 1 (attributed):
          0 Nest 70B89F27-1634-3580-A695-57CDB41D7743 0x7b 0x12345
          1 Nest 70B89F27-1634-3580-A695-57CDB41D7743 0x1c8 0x12492
          Thread 0:
          0 libsystem_kernel.dylib 0D1C2B3A-4F5E-6D7C-8B9A-0F1E2D3C4B5A 0x1000 0x1a2705000

          """
        ),
      ]
    )
  }

  @Test func mapsObjectiveCExceptionWithoutArguments() throws {
    let crash = diagnostics[1]
    #expect(crash.body == "App crashed: NSRangeException")
    #expect(crash.attributes["exception.type"] == .string("NSRangeException"))
    #expect(
      crash.attributes["exception.message"]
        == .string("*** -[__NSArrayM objectAtIndex:]: index %lu beyond bounds [0 .. %lu]")
    )
    #expect(crash.attributes["os.name"] == .string("macOS"))
    #expect(crash.attributes["exception.stacktrace"] == nil)
  }

  @Test func mapsHang() {
    let hang = diagnostics[2]
    #expect(hang.body == "App hung for 1,500 ms")
    #expect(hang.attributes["app.hang.duration"] == .double(1.5))
    #expect(hang.attributes["service.version"] == .string("1.1.0 (41)"))
    #expect(hang.attributes["app.crash.id"] == nil)
    #expect(hang.attributes["exception.type"] == nil)
    #expect(
      hang.attributes["exception.stacktrace"]
        == .string("Thread 0 (attributed):\n0 Nest 70B89F27-1634-3580-A695-57CDB41D7743 0xff 0x123c9 (20 samples)\n")
    )
  }

  @Test func mapsResourceDiagnostics() {
    #expect(diagnostics[3].attributes["metrickit.cpu.total_time"] == .string("90 sec"))
    #expect(diagnostics[3].attributes["metrickit.cpu.total_sampled_time"] == .string("180 sec"))
    #expect(diagnostics[4].attributes["metrickit.disk.writes_caused"] == .string("2,147 MB"))
    #expect(diagnostics[5].attributes["metrickit.launch.duration"] == .string("4 sec"))
    #expect(diagnostics[5].body == "App launched slowly")
  }

  @Test func identifiesDiagnosticsStably() {
    #expect(Set(diagnostics.map(\.id)).count == diagnostics.count)
    #expect(Diagnostic.all(in: payload).map(\.id) == diagnostics.map(\.id))
  }

  @Test func prefersGivenEnd() {
    let end = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(Diagnostic.all(in: payload, end: end).allSatisfy { $0.timestamp == end })
  }

  @Test func truncatesStacktrace() throws {
    let frame = #"""
      {"binaryUUID": "70B89F27-1634-3580-A695-57CDB41D7743", "offsetIntoBinaryTextSegment": 1,
       "binaryName": "Nest", "address": 2}
      """#
    let frames = Array(repeating: frame, count: 5000).joined(separator: ",")
    let tree = try JSONSerialization.jsonObject(
      with: Data(#"{"callStacks": [{"threadAttributed": true, "callStackRootFrames": [\#(frames)]}]}"#.utf8)
    )
    let text = try #require(Diagnostic.stacktrace(tree))
    #expect(text.utf8.count <= Diagnostic.maxStacktraceSize)
    #expect(text.hasSuffix("... truncated\n"))
  }

  @Test func ignoresInvalidJSON() {
    #expect(Diagnostic.all(in: Data("[]".utf8)).isEmpty)
  }
}
