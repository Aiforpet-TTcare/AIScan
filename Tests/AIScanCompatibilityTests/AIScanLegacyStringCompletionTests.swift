import UIKit
import XCTest
import AIScanCore
import AIScan
@_spi(AIScanLifecycle) @testable import AIScanCameraUI

/// The 1.x/2.x `(String?, Error?)` completion must keep its two outcomes:
/// `result` is the exact partner payload JSON on completion and `nil` otherwise,
/// and `error` is always `nil` exactly as those releases delivered it.
@MainActor
final class AIScanLegacyStringCompletionTests: XCTestCase {
    private let payload: [String: Any] = [
        "diagId": 12_345,
        "recordId": "dx-legacy",
        "status": "OK",
        "petId": "petId",
        "userId": NSNull(),
        "details": [["positionCode": "EYER", "diseaseCode": "opacity"]],
    ]

    override func setUp() {
        super.setUp()
        AIScanManager.configure(publishableKey: "tt_pk_test_xxxxxxxxxxxxxxxxxxxxxxxx")
    }

    override func tearDown() {
        AIScanManager.clearConfiguration()
        super.tearDown()
    }

    private func makeCamera(
        completion: @escaping (String?, Error?) -> Void
    ) throws -> AIScanCameraViewController {
        let camera = try AIScanManager.makeCameraViewController(
            petType: .dog,
            partType: .eye,
            enableResultView: false,
            completion: completion
        ) as! AIScanCameraViewController
        camera.beginsScanningAutomatically = false
        camera.loadViewIfNeeded()
        return camera
    }

    func testHostDismissalAfterTemporaryPresentationReportsCancellationOnce() async throws {
        let applicationWindow = UIApplication.shared.delegate?.window ?? nil
        try XCTSkipUnless(applicationWindow?.rootViewController != nil,
            "Requires a hosted UIKit test.")
        let host = UIViewController()
        let window = applicationWindow?.windowScene.map { UIWindow(windowScene: $0) }
            ?? UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            applicationWindow?.makeKeyAndVisible()
        }

        for (enabled, restore) in [(false, true), (true, true), (true, false)] {
            var callbacks: [(String?, Error?)] = []
            let camera = try XCTUnwrap(AIScanManager.makeCameraViewController(
                petType: .dog, partType: .eye, enableScanOutcome: enabled,
                completion: { callbacks.append(($0, $1)) }
            ) as? AIScanCameraViewController)
            camera.beginsScanningAutomatically = false
            var outcomes: [AIScanManager.ScanOutcome] = []
            XCTAssertEqual(AIScanManager.observeScanOutcome(on: camera) { outcomes.append($0) }, enabled)
            let presented = expectation(description: "camera presented")
            host.present(camera, animated: false) { presented.fulfill() }
            await fulfillment(of: [presented], timeout: 2)
            let cover = UIViewController()
            cover.modalPresentationStyle = .fullScreen
            let covered = expectation(description: "camera covered")
            camera.present(cover, animated: false) { covered.fulfill() }
            await fulfillment(of: [covered], timeout: 2)
            if restore {
                let restored = expectation(description: "camera restored")
                camera.dismiss(animated: false) { restored.fulfill() }
                await fulfillment(of: [restored], timeout: 2)
            }
            XCTAssertTrue(outcomes.isEmpty)
            XCTAssertTrue(callbacks.isEmpty)

            let dismissed = expectation(description: "camera dismissed by host")
            host.dismiss(animated: false) { dismissed.fulfill() }
            await fulfillment(of: [dismissed], timeout: 2)
            XCTAssertEqual(outcomes.count, enabled ? 1 : 0)
            XCTAssertEqual(callbacks.count, enabled ? 1 : 0)
            if enabled {
                XCTAssertEqual(outcomes.first?.events.map { $0.eventName }, ["SCAN_CANCELLED"])
                XCTAssertNil(outcomes.first?.error)
                XCTAssertNil(callbacks.first?.0)
                XCTAssertNil(callbacks.first?.1)
            }
        }
    }

    func testOutcomeAndObserverDoNotChangeLegacyCompletion() throws {
        for enabled in [false, true] {
            for registered in [false, true] {
                for success in [false, true] {
                    var callbacks: [(String?, Error?)] = []
                    let camera = try XCTUnwrap(AIScanManager.makeCameraViewController(
                        petType: .dog, partType: .eye, enableScanOutcome: enabled,
                        completion: { callbacks.append(($0, $1)) }
                    ) as? AIScanCameraViewController)
                    camera.beginsScanningAutomatically = false
                    camera.loadViewIfNeeded()
                    if registered {
                        XCTAssertEqual(AIScanManager.observeScanOutcome(on: camera) { _ in }, enabled)
                    }
                    if success {
                        camera.onResult?(AISCDisplayResult(
                            status: "completed", diagnosisID: "dx-legacy", symptoms: [],
                            contractResult: AISCContractResult(schema: "ttcare.anomaly-check.v1", payload: payload)
                        ))
                    } else {
                        camera.onFailure?(NSError(domain: AISCErrorDomain, code: 101))
                    }
                    camera.onClose?()
                    XCTAssertEqual(callbacks.count, 1)
                    let callback = try XCTUnwrap(callbacks.first)
                    XCTAssertNil(callback.1)
                    if success {
                        let json = try XCTUnwrap(callback.0)
                        let object = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSDictionary
                        XCTAssertTrue(object?.isEqual(to: payload) == true)
                    } else {
                        XCTAssertNil(callback.0)
                    }
                }
            }
        }
    }

    func testCompletedScanDeliversDirectPayloadJSONAndNilError() throws {
        var received: (result: String?, error: Error?)?
        let camera = try makeCamera { received = ($0, $1) }

        camera.onResult?(AISCDisplayResult(
            status: "completed",
            diagnosisID: "dx-legacy",
            symptoms: [],
            contractResult: AISCContractResult(
                schema: "ttcare.anomaly-check.v1",
                payload: payload
            )
        ))

        let callback = try XCTUnwrap(received)
        XCTAssertNil(callback.error)
        let json = try XCTUnwrap(callback.result)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        )
        XCTAssertTrue(NSDictionary(dictionary: object).isEqual(to: payload))
        XCTAssertNil(object["schema"], "Transport envelope must not leak into legacy JSON")
        XCTAssertNil(object["payload"])
    }

    func testMultiCallbackDeliversOnlyTheOrderedRootArrayOnceIncludingFailures() throws {
        var callbacks: [(String?, Error?)] = []
        let camera = try AIScanManager.makeCameraViewController(
            petType: .dog, partType: .eye, enableMultiMode: true, enableResultView: false,
            completion: { (json: String?, error: Error?) in callbacks.append((json, error)) }
        ) as! AIScanCameraViewController
        camera.beginsScanningAutomatically = false
        camera.loadViewIfNeeded()
        let success = AISCDisplayResult(status: "completed", diagnosisID: "ok", symptoms: [],
            contractResult: AISCContractResult(schema: "native.v1", payload: payload))
        let outcomes = [
            AIScanMultiPhotoOutcome(photoID: "first", photoIndex: 1, result: nil,
                error: NSError(domain: AISCErrorDomain, code: 408), errorMessage: "Try again", analysisSubpart: "left", analysisPosition: nil),
            AIScanMultiPhotoOutcome(photoID: "second", photoIndex: 2, result: success,
                error: nil, errorMessage: nil, analysisSubpart: "right", analysisPosition: nil),
        ]
        camera.onMultiResults?(outcomes)
        camera.onMultiResults?(outcomes)
        camera.onClose?()
        XCTAssertEqual(callbacks.count, 1)
        let callback = try XCTUnwrap(callbacks.first)
        XCTAssertNil(callback.1)
        let root = try JSONSerialization.jsonObject(with: Data(try XCTUnwrap(callback.0).utf8))
        XCTAssertNil(root as? [String: Any], "No results wrapper is sent to the host app.")
        let entries = try XCTUnwrap(root as? [[String: Any]])
        XCTAssertEqual(entries.compactMap { $0["status"] as? String }, ["ERROR", "OK"])
        XCTAssertEqual(entries.first?["error"] as? [String: Any] != nil, true)
        XCTAssertEqual(entries.last as NSDictionary?, payload as NSDictionary)
        for entry in entries {
            XCTAssertNil(entry["photoId"])
            XCTAssertNil(entry["photoIndex"])
            XCTAssertNil(entry["result"])
        }
    }

    func testServerErrorDeliversNilLikeTheOriginalHTTP500() throws {
        var received: (result: String?, error: Error?)?
        let camera = try makeCamera { received = ($0, $1) }

        // Core reports a failed diagnosis (sdk_result.status ERROR) as a
        // non-retryable failure; the partner error DTO never becomes a result.
        camera.onFailure?(NSError(
            domain: AISCErrorDomain,
            code: AISCErrorCode.serverUnavailable.rawValue,
            userInfo: [AISCDisplayReasonKey: "UPSTREAM_FAILED", AISCRetryableKey: false]
        ))

        let callback = try XCTUnwrap(received)
        XCTAssertNil(callback.result, "1.x/2.x never received the error DTO")
        XCTAssertNil(callback.error)
    }

    func testTypedFacadeRetainsCoreErrorIdentityAndAdditiveDetails() throws {
        var errors: [NSError] = []
        let camera = try XCTUnwrap(AIScanManager.makeCameraViewController(
            petType: .dog, partType: .eye
        ) { (result: Result<AIScanResult, Error>) in
            guard case .failure(let error) = result else { return XCTFail("Expected failure") }
            errors.append(error as NSError)
        } as? AIScanCameraViewController)
        let error = NSError(domain: AISCErrorDomain, code: AISCErrorCode.invalidConfiguration.rawValue,
            userInfo: [AISCDisplayReasonKey: "server_analysis_required", AISCRetryableKey: false,
                       "reason": "server_analysis_required",
                       NSLocalizedRecoverySuggestionErrorKey: "Check project configuration."])
        camera.onFailure?(error)
        camera.onFailure?(error)

        XCTAssertEqual(errors.count, 1)
        let delivered = try XCTUnwrap(errors.first)
        XCTAssertTrue(delivered === error)
        XCTAssertEqual(delivered.domain, AISCErrorDomain)
        XCTAssertEqual(delivered.code, 100)
        XCTAssertEqual(delivered.userInfo["reason"] as? String, "server_analysis_required")
        XCTAssertEqual(delivered.localizedRecoverySuggestion, "Check project configuration.")
    }

    func testMultiClosesBeforeCallbackRegardlessOfResultViewFlag() async throws {
        for enableResultView in [false, true] {
            try await assertMultiClosesBeforeCallback(enableResultView: enableResultView)
        }
    }

    func testMultiDoesNotApplyOrPresentACustomResultController() async throws {
        let custom = RecordingResultController()
        try await assertMultiClosesBeforeCallback(enableResultView: true, custom: custom)
        XCTAssertEqual(custom.applyCount, 0)
        XCTAssertNil(custom.presentingViewController)
    }

    private func assertMultiClosesBeforeCallback(
        enableResultView: Bool,
        custom: RecordingResultController? = nil
    ) async throws {
        let applicationWindow = UIApplication.shared.delegate?.window ?? nil
        try XCTSkipUnless(applicationWindow?.rootViewController != nil,
            "UIKit presentation is verified by the hosted SPM and CocoaPods consumer tests.")
        let host = UIViewController()
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: UIScreen.main.bounds)
        }
        window.rootViewController = host
        window.makeKeyAndVisible()
        let animationsWereEnabled = UIView.areAnimationsEnabled
        UIView.setAnimationsEnabled(false)
        defer {
            window.isHidden = true
            applicationWindow?.makeKeyAndVisible()
            UIView.setAnimationsEnabled(animationsWereEnabled)
        }
        let completed = expectation(description: "callback after SDK dismissal")
        var callbacks: [String] = []
        let camera = try AIScanManager.makeCameraViewController(
            petType: .dog, partType: .eye,
            enableMultiMode: true, enableResultView: enableResultView,
            resultViewController: custom,
            completion: { (json: String?, error: Error?) in
                XCTAssertNil(host.presentedViewController, "The host must be free to navigate in completion.")
                XCTAssertNil(error)
                if let json { callbacks.append(json) }
                completed.fulfill()
            }
        ) as! AIScanCameraViewController
        camera.beginsScanningAutomatically = false
        let presented = expectation(description: "camera presented")
        host.present(camera, animated: false) { presented.fulfill() }
        await fulfillment(of: [presented], timeout: 2)
        let success = AISCDisplayResult(status: "completed", diagnosisID: "ok", symptoms: [],
            contractResult: AISCContractResult(schema: "native.v1", payload: payload))
        let outcomes = [
            AIScanMultiPhotoOutcome(photoID: "first", photoIndex: 1, result: success,
                error: nil, errorMessage: nil, analysisSubpart: nil, analysisPosition: nil),
            AIScanMultiPhotoOutcome(photoID: "second", photoIndex: 2, result: nil,
                error: NSError(domain: AISCErrorDomain, code: 408), errorMessage: "Try again",
                analysisSubpart: nil, analysisPosition: nil),
        ]
        camera.onMultiResults?(outcomes)
        camera.onMultiResults?(outcomes)
        camera.onClose?()
        await fulfillment(of: [completed], timeout: 2)
        XCTAssertEqual(callbacks.count, 1)
        XCTAssertNil(camera.presentedViewController, "Multi scans never present a result screen.")
        let entries = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(try XCTUnwrap(callbacks.first).utf8)) as? [[String: Any]])
        XCTAssertEqual(entries.compactMap { $0["status"] as? String }, ["OK", "ERROR"])
        XCTAssertEqual(entries.first as NSDictionary?, payload as NSDictionary)
    }

    func testFailedScanDeliversNilResultAndNilError() throws {
        var received: (result: String?, error: Error?)?
        let camera = try makeCamera { received = ($0, $1) }

        camera.onFailure?(NSError(
            domain: AISCErrorDomain,
            code: 1,
            userInfo: [AISCRetryableKey: false]
        ))

        let callback = try XCTUnwrap(received)
        XCTAssertNil(callback.result)
        XCTAssertNil(callback.error, "1.x/2.x never populated error")
    }

    func testRetryableFailureStaysInsideTheCamera() throws {
        var callbackCount = 0
        let camera = try makeCamera { _, _ in callbackCount += 1 }

        camera.onFailure?(NSError(
            domain: AISCErrorDomain,
            code: 1,
            userInfo: [AISCRetryableKey: true]
        ))

        XCTAssertEqual(callbackCount, 0, "Retake is handled by the camera, never by the host")
    }

    func testClosingWithoutAResultDeliversNilResultAndNilError() throws {
        var received: (result: String?, error: Error?)?
        let camera = try makeCamera { received = ($0, $1) }

        camera.onClose?()

        let callback = try XCTUnwrap(received)
        XCTAssertNil(callback.result)
        XCTAssertNil(callback.error, "1.x/2.x never populated error")
    }

    func testShowCameraAcceptsTheLegacyTwoArgumentTrailingClosure() throws {
        let host = UIViewController()
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        let camera = try AIScanManager.showCamera(
            petType: .dog,
            partType: .eye,
            on: host
        ) { result, error in
            _ = (result, error)
        }
        (camera as? AIScanCameraViewController)?.beginsScanningAutomatically = false
        host.dismiss(animated: false)
        XCTAssertTrue(camera is AIScanCameraViewController)
    }
}

@MainActor
private final class RecordingResultController: UIViewController, AIScanResultViewControlling {
    private(set) var applyCount = 0
    func apply(result: AIScanResult) { applyCount += 1 }
}
