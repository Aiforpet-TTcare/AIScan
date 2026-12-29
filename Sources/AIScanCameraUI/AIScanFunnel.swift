import Foundation
import AIScanCore

/// Minimal partner payload. No identifiers, images or exception text.
public struct AIScanFunnelEvent: Codable, Sendable {
    public let eventName: String
    /// Unix time in milliseconds.
    public let timestamp: Int64
    public let errorCode: String?
}

/// One optional report per finished scan, independent of the original result.
public struct AIScanOutcome: Codable, Sendable {
    public struct Failure: Codable, Sendable {
        public let code: String
    }

    public let events: [AIScanFunnelEvent]
    /// Only terminal failures have an error. Cancellation is an event.
    public let error: Failure?

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(events, forKey: .events)
        // Explicit null on success and cancellation, matching Android.
        try container.encode(error, forKey: .error)
    }
}

@MainActor
final class AIScanFunnel {
    var observer: ((AIScanOutcome) -> Void)?
    private var events: [AIScanFunnelEvent] = []
    private(set) var ended = false

    func complete(error: AIScanOutcome.Failure? = nil) {
        guard !ended else { return }
        ended = true
        let callback = observer
        observer = nil
        let outcome = AIScanOutcome(events: events, error: error)
        events.removeAll()
        callback?(outcome)
    }

    private func emit(_ name: String, code: String? = nil, terminal: Bool = false) {
        guard !ended else { return }
        if observer != nil {
            events.append(AIScanFunnelEvent(eventName: name,
                                            timestamp: Int64(Date().timeIntervalSince1970 * 1000),
                                            errorCode: terminal ? nil : code))
        }
        if terminal { complete(error: code.map { .init(code: $0) }) }
    }

    func captured() { emit("CAPTURE_COMPLETED") }
    func accepted() { emit("ANALYSIS_STARTED") }
    func retry(_ error: Error) { emit("SCAN_RETRYABLE_ERROR", code: Self.code(error as NSError)) }
    func batchFailed() { emit("SCAN_FAILED", code: "ANALYSIS_ERROR", terminal: true) }
    func timeout() { emit("CAPTURE_TIMEOUT") }
    func quality() { emit("QUALITY_REJECTED") }
    func cancel() { emit("SCAN_CANCELLED", terminal: true) }

    func failed(_ error: Error) {
        let ns = error as NSError
        guard ns.userInfo[AISCRetryableKey] as? Bool != true else { return }
        if error is AIScanCameraViewControllerError {
            emit("SCAN_FAILED", code: "PERMISSION_DENIED", terminal: true)
        } else if ns.domain == AISCErrorDomain && ns.code == AISCErrorCode.cancelled.rawValue {
            cancel()
        } else {
            emit("SCAN_FAILED", code: Self.code(ns), terminal: true)
        }
    }

    private static func code(_ error: NSError) -> String {
        guard error.domain == AISCErrorDomain else { return "UNKNOWN_ERROR" }
        if error.userInfo[AISCHTTPublicStatusKey] as? Int == 429 { return "RATE_LIMITED" }
        switch error.code {
        case 101, 102, 104: return "AUTH_ERROR"
        case 103: return "LIMIT_EXCEEDED"
        case 200: return "NETWORK_ERROR"
        case 201: return "REQUEST_TIMEOUT"
        case 500, 501, 502: return "ANALYSIS_ERROR"
        default: return "UNKNOWN_ERROR"
        }
    }
}
