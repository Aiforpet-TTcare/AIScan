@preconcurrency import AVFoundation
import UIKit
@preconcurrency import AIScanCore

struct AIScanPreparationProgressSnapshot: Equatable {
    let normalizedProgress: Double
    let bytesWritten: Int64
    let totalBytes: Int64
    let bytesPerSecond: Double
}

@MainActor
public protocol AIScanCameraControllerDelegate: AnyObject {
    func aiscanCameraController(_ controller: AIScanCameraController, didUpdate evaluation: AISCFrameEvaluation)
    func aiscanCameraController(_ controller: AIScanCameraController, didCapture evaluation: AISCFrameEvaluation)
    func aiscanCameraController(_ controller: AIScanCameraController, didCapturePreview image: UIImage)
    func aiscanCameraController(_ controller: AIScanCameraController, didCollect input: AISCImageInput, preview: UIImage)
    func aiscanCameraController(_ controller: AIScanCameraController, didUpdateDiagnosisProgress progress: Double)
    func aiscanCameraController(_ controller: AIScanCameraController, didRequest questionnaire: AISCQuestionnaire)
    func aiscanCameraController(_ controller: AIScanCameraController, didProduce result: AISCDisplayResult)
    func aiscanCameraController(_ controller: AIScanCameraController, didFail error: Error)
}

public extension AIScanCameraControllerDelegate {
    func aiscanCameraController(_ controller: AIScanCameraController, didCollect input: AISCImageInput, preview: UIImage) {}
    func aiscanCameraController(_ controller: AIScanCameraController, didCapturePreview image: UIImage) {}
    func aiscanCameraController(_ controller: AIScanCameraController, didUpdateDiagnosisProgress progress: Double) {}
    func aiscanCameraController(_ controller: AIScanCameraController, didRequest questionnaire: AISCQuestionnaire) {}
    func aiscanCameraController(_ controller: AIScanCameraController, didProduce result: AISCDisplayResult) {}
}

public final class AIScanCameraController: NSObject, @unchecked Sendable {
    /// The UI may render this session, but the private Core owns and configures it.
    public var captureSession: AVCaptureSession { cameraEngine.captureSession }
    @MainActor
    public weak var delegate: AIScanCameraControllerDelegate?
    public var automaticallyCapturesReadyFrames: Bool = false {
        didSet {
            cameraEngine.automaticallyCapturesReadyFrames = automaticallyCapturesReadyFrames
        }
    }

    private let cameraEngine: AISCCameraEngineControlling
    var analysisMode: AISCAnalysisMode { cameraEngine.analysisMode }
    private static let previewRenderer = CIContext(options: [
        .cacheIntermediates: false,
    ])

    public convenience init(publishableKey: String) {
        self.init(configuration: AISCConfiguration(publishableKey: publishableKey))
    }

    public init(configuration: AISCConfiguration) {
        self.cameraEngine = AISCCameraEngine(configuration: configuration)
        super.init()
        self.cameraEngine.delegate = self
    }

    init(cameraEngine: AISCCameraEngineControlling) {
        self.cameraEngine = cameraEngine
        super.init()
        self.cameraEngine.delegate = self
    }

    public func requestCameraAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            cameraEngine.requestCameraAccess { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    public func prepare(context: AISCScanContext, completion: @escaping (Error?) -> Void) {
        let completion = AIScanUncheckedSendable(completion)
        cameraEngine.prepare(with: context) { error in
            completion.value(error)
        }
    }

    public func prepare(
        context: AISCScanContext,
        progress: @escaping (Double) -> Void,
        completion: @escaping (Error?) -> Void
    ) {
        let progress = AIScanUncheckedSendable(progress)
        let completion = AIScanUncheckedSendable(completion)
        cameraEngine.prepare(with: context, progress: { value in
            progress.value(value)
        }) { error in
            completion.value(error)
        }
    }

    func prepare(
        context: AISCScanContext,
        detailedProgress: @escaping (AIScanPreparationProgressSnapshot) -> Void,
        completion: @escaping (Error?) -> Void
    ) {
        let detailedProgress = AIScanUncheckedSendable(detailedProgress)
        let completion = AIScanUncheckedSendable(completion)
        cameraEngine.prepare(with: context, detailedProgress: { normalized, written, total, speed in
            detailedProgress.value(
                AIScanPreparationProgressSnapshot(
                    normalizedProgress: normalized,
                    bytesWritten: written,
                    totalBytes: total,
                    bytesPerSecond: speed
                )
            )
        }) { error in
            completion.value(error)
        }
    }

    public func configure(position: AVCaptureDevice.Position = .back) throws {
        do {
            try cameraEngine.configure(position: position, disable4K: false)
        } catch {
            throw mappedCameraError(error)
        }
    }

    public func makePreviewLayer(videoGravity: AVLayerVideoGravity = .resizeAspectFill) -> AVCaptureVideoPreviewLayer {
        let layer = AVCaptureVideoPreviewLayer(session: captureSession)
        layer.videoGravity = videoGravity
        return layer
    }

    @MainActor
    public func attachPreview(to view: UIView, videoGravity: AVLayerVideoGravity = .resizeAspectFill) {
        let layer = makePreviewLayer(videoGravity: videoGravity)
        layer.frame = view.bounds
        view.layer.insertSublayer(layer, at: 0)
    }

    public func startRunning() {
        cameraEngine.startRunning()
    }

    public func stopRunning() {
        cameraEngine.stopRunning()
    }

    public func setTorchEnabled(_ enabled: Bool) throws {
        do {
            try cameraEngine.setTorchEnabled(enabled)
        } catch {
            throw mappedCameraError(error)
        }
    }

    public func setZoomFactor(_ factor: CGFloat) throws {
        do {
            try cameraEngine.setZoomFactor(factor)
        } catch {
            throw mappedCameraError(error)
        }
    }

    public func scaleZoom(by scale: CGFloat) throws {
        do {
            try cameraEngine.scaleZoom(by: scale)
        } catch {
            throw mappedCameraError(error)
        }
    }

    public func captureNextFrame() {
        cameraEngine.requestCapture()
    }

    func beginCaptureAttempt() {
        cameraEngine.beginCaptureAttempt?()
    }

    func captureAttemptStopped(byUser user: Bool) {
        cameraEngine.captureAttemptStopped?(byUser: user)
    }

    func captureAttemptTimedOut() {
        cameraEngine.captureAttemptTimedOut?()
    }

    func albumDidOpen() {
        cameraEngine.albumDidOpen?()
    }

    func albumDidCancel() {
        cameraEngine.albumDidCancel?()
    }

    func resultDidBecomeVisible() {
        cameraEngine.resultDidBecomeVisible?()
    }

    func sessionWillBegin(context: AISCScanContext) {
        cameraEngine.sessionWillBegin?(context: context)
    }

    func sessionWillEnd(reason: String) {
        cameraEngine.sessionWillEnd?(reason: reason)
    }

    func albumPhotoDidQueue() {
        cameraEngine.albumPhotoDidQueue?()
    }

    func photoBatchDidSubmit(count: Int) {
        cameraEngine.photoBatchDidSubmit?(count: count)
    }

    func photoBatchDidComplete(count: Int, successCount: Int, diagnosisIdentifiers: [String]) {
        cameraEngine.photoBatchDidComplete?(count: count, successCount: successCount,
                                            diagnosisIdentifiers: diagnosisIdentifiers)
    }

    func configurePhoto(_ context: AISCScanContext, photoID: String, photoIndex: Int) {
        cameraEngine.configurePhoto?(context, photoID: photoID, photoIndex: photoIndex)
    }

    func resultDidShare() {
        cameraEngine.resultDidShare?()
    }

    /// Converts the selected UIImage to the private Core image input.
    func diagnosePhoto(_ image: UIImage) throws {
        guard image.size.width >= 100, image.size.height >= 100 else {
            throw NSError(
                domain: AISCErrorDomain,
                code: AISCErrorCode.invalidInput.rawValue,
                userInfo: [
                    AISCDisplayReasonKey: "해상도가 너무 낮습니다. 더 선명한 사진으로 시도해 주세요.",
                    AISCRetryableKey: true,
                ]
            )
        }
        cameraEngine.diagnosePhoto(try uprightPhotoImage(image))
    }

    func setPhotoCollectionEnabled(_ enabled: Bool) {
        cameraEngine.setPhotoCollectionEnabled?(enabled)
    }

    func makePhotoInput(_ image: UIImage) throws -> AISCImageInput {
        guard let makeInput = cameraEngine.photoInput,
              let input = makeInput(try uprightPhotoImage(image)) else {
            throw AIScanCameraControllerError.cannotCreateImageInput
        }
        return input
    }

    func uploadPhoto(_ input: AISCImageInput, progress: @escaping (Double) -> Void,
                     completion: @escaping (AISCUploadedPhoto?, Error?) -> Void) {
        guard let upload = cameraEngine.uploadPhoto else {
            completion(nil, AIScanCameraControllerError.cannotCreateImageInput)
            return
        }
        let progress = AIScanUncheckedSendable(progress)
        let completion = AIScanUncheckedSendable(completion)
        upload(input, { progress.value($0) }, { completion.value($0, $1) })
    }

    func diagnoseUploadedPhoto(_ photo: AISCUploadedPhoto) {
        cameraEngine.diagnoseUploadedPhoto?(photo)
    }

    func diagnoseUploadedPhoto(_ photo: AISCUploadedPhoto, captureIdentifier: String, photoIndex: Int, photoCount: Int) {
        cameraEngine.diagnoseUploadedPhoto?(photo, captureIdentifier: captureIdentifier, photoIndex: photoIndex, photoCount: photoCount)
    }

    func inspectAlbumPhoto(
        _ photo: AIScanAlbumPhoto,
        part: AISCPartType,
        completion: @escaping (AIScanAlbumQualityReport) -> Void
    ) {
        let report = AIScanAlbumQualityReport(metadata: photo.metadata, part: part)
        guard report.originalIsValid, report.requiresInspection else { completion(report); return }
        guard let measure = cameraEngine.measurePhotoSubject else {
            completion(report.measured(nil, issue: "detect"))
            return
        }
        // Core's measurement completion is dispatched to the main queue.
        // Match the existing prepare adapters at the ObjC @Sendable boundary.
        let completion = AIScanUncheckedSendable(completion)
        do {
            let image = try uprightPhotoImage(photo.image)
            measure(image) { size, error in
                completion.value(report.measured(error == nil ? size : nil,
                    issue: error == nil ? nil : "detect", error: error as NSError?))
            }
        } catch {
            completion.value(report.measured(nil, issue: "detect", error: error as NSError))
        }
    }

    private func uprightPhotoImage(_ image: UIImage) throws -> CIImage {
        let sourceImage: CIImage
        if let cgImage = image.cgImage {
            sourceImage = CIImage(cgImage: cgImage)
        } else if let ciImage = image.ciImage {
            sourceImage = ciImage
        } else {
            throw AIScanCameraControllerError.cannotCreateImageInput
        }
        let exifOrientation: Int32
        switch image.imageOrientation {
        case .up: exifOrientation = 1
        case .upMirrored: exifOrientation = 2
        case .down: exifOrientation = 3
        case .downMirrored: exifOrientation = 4
        case .leftMirrored: exifOrientation = 5
        case .right: exifOrientation = 6
        case .rightMirrored: exifOrientation = 7
        case .left: exifOrientation = 8
        @unknown default: exifOrientation = 1
        }
        return sourceImage.oriented(forExifOrientation: exifOrientation)
    }

    public func resetCaptureAttempt() {
        cameraEngine.resetCaptureAttempt()
    }

    public func reset() {
        cameraEngine.reset()
    }

    public func cancel() {
        cameraEngine.cancel()
    }

    /// Submits display-safe answers to the private Core. Core alone owns
    /// serialization, transport, retry, persistence, and diagnostic events.
    public func submitQuestionnaireAnswers(_ answers: [AISCQuestionnaireAnswer]) {
        cameraEngine.submitQuestionnaireAnswers(answers)
    }

    private func notifyUpdate(_ evaluation: AISCFrameEvaluation) {
        let evaluation = AIScanUncheckedSendable(evaluation)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.aiscanCameraController(self, didUpdate: evaluation.value)
        }
    }

    private func notifyCapture(_ evaluation: AISCFrameEvaluation) {
        let evaluation = AIScanUncheckedSendable(evaluation)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.aiscanCameraController(self, didCapture: evaluation.value)
        }
    }

    private func notifyCapturePreview(_ previewImage: CIImage) {
        let extent = previewImage.extent.integral
        guard !extent.isInfinite,
              !extent.isNull,
              !extent.isEmpty,
              let cgImage = Self.previewRenderer.createCGImage(
                  previewImage,
                  from: extent
              ) else {
            return
        }
        let renderedImage = AIScanUncheckedSendable(
            UIImage(cgImage: cgImage, scale: 1, orientation: .up)
        )
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.aiscanCameraController(
                self,
                didCapturePreview: renderedImage.value
            )
        }
    }

    @objc(cameraEngineDidCollectImageInput:)
    public func cameraEngineDidCollectImageInput(_ input: AISCImageInput) {
        guard let pixels = input.pixelBuffer else { return }
        let image = CIImage(cvPixelBuffer: pixels)
        guard let cgImage = Self.previewRenderer.createCGImage(image, from: image.extent) else { return }
        let value = AIScanUncheckedSendable((input, UIImage(cgImage: cgImage)))
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.aiscanCameraController(self, didCollect: value.value.0, preview: value.value.1)
        }
    }

    private func notifyResult(_ result: AISCDisplayResult) {
        let result = AIScanUncheckedSendable(result)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.aiscanCameraController(self, didProduce: result.value)
        }
    }

    private func notifyDiagnosisProgress(_ progress: Double) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.aiscanCameraController(self, didUpdateDiagnosisProgress: progress)
        }
    }

    private func notifyQuestionnaire(_ questionnaire: AISCQuestionnaire) {
        let questionnaire = AIScanUncheckedSendable(questionnaire)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.aiscanCameraController(
                self,
                didRequest: questionnaire.value
            )
        }
    }

    private func notifyFailure(_ error: Error) {
        let error = AIScanUncheckedSendable(error)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.delegate?.aiscanCameraController(self, didFail: error.value)
        }
    }

    private func mappedCameraError(_ error: Error) -> Error {
        let reason = (error as NSError).userInfo[AISCDisplayReasonKey] as? String
        switch reason {
        case "camera_unavailable":
            return AIScanCameraControllerError.cameraUnavailable
        case "cannot_add_camera_input":
            return AIScanCameraControllerError.cannotAddInput
        case "cannot_add_camera_output":
            return AIScanCameraControllerError.cannotAddOutput
        case "unsupported_session_preset":
            return AIScanCameraControllerError.unsupportedSessionPreset
        case "invalid_zoom", "invalid_zoom_scale":
            return AIScanCameraControllerError.notConfigured
        case "torch_unavailable":
            return AIScanCameraControllerError.torchUnavailable
        default:
            return error
        }
    }

}

extension AIScanCameraController: AISCCameraEngineDelegate {
    public func cameraEngineDidUpdateFrameState(_ evaluation: AISCFrameEvaluation) {
        notifyUpdate(evaluation)
    }

    public func cameraEngineDidAcceptCaptureState(_ evaluation: AISCFrameEvaluation) {
        notifyCapture(evaluation)
    }

    public func cameraEngineDidAcceptPreviewImage(_ previewImage: CIImage) {
        notifyCapturePreview(previewImage)
    }

    public func cameraEngineDidUpdateProgress(_ normalizedProgress: Double) {
        notifyDiagnosisProgress(normalizedProgress)
    }

    public func cameraEngineDidRequest(_ questionnaire: AISCQuestionnaire) {
        notifyQuestionnaire(questionnaire)
    }

    public func cameraEngineDidComplete(_ result: AISCDisplayResult) {
        notifyResult(result)
    }

    public func cameraEngineDidFail(_ error: Error) {
        notifyFailure(error)
    }
}

public enum AIScanCameraControllerError: Error {
    case cameraUnavailable
    case cannotAddInput
    case cannotAddOutput
    case unsupportedSessionPreset
    case notConfigured
    case torchUnavailable
    case emptyFrameEvaluation
    case emptyCaptureEvaluation
    case cannotCreateImageInput
    case emptyDiagnosisResult
}

private struct AIScanUncheckedSendable<Value>: @unchecked Sendable {
    let value: Value

    init(_ value: Value) {
        self.value = value
    }
}
