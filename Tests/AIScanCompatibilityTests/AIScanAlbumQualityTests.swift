import UIKit
import XCTest
import AIScanCore
import ImageIO
@testable import AIScanCameraUI

@MainActor
final class AIScanAlbumQualityTests: XCTestCase {
    private func sourceFixture(_ name: String) throws -> URL {
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("tmp/album-source-limit-tests")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(UUID().uuidString + "-" + name)
    }

    private func oversizedSource() throws -> URL {
        let url = try sourceFixture("oversize.jpg")
        XCTAssertTrue(FileManager.default.createFile(atPath: url.path, contents: Data()))
        let file = try FileHandle(forWritingTo: url)
        try file.truncate(atOffset: UInt64(AIScanAlbumPhoto.maximumSourceByteCount + 1))
        try file.close()
        return url
    }

    func testSourceFileAcceptsExactly24MiBAndRejectsOneExtraByte() throws {
        var data = try XCTUnwrap(try photo().image.jpegData(compressionQuality: 0.9))
        data.append(Data(repeating: 0, count: AIScanAlbumPhoto.maximumSourceByteCount - data.count))
        let url = try sourceFixture("boundary.jpg")
        try data.write(to: url)
        XCTAssertEqual(try AIScanAlbumPhoto.sourceData(at: url).count, 24 * 1_024 * 1_024)
        XCTAssertNotNil(AIScanAlbumPhoto(data: data))
        data.append(0)
        try data.write(to: url)
        XCTAssertThrowsError(try AIScanAlbumPhoto.sourceData(at: url)) {
            XCTAssertEqual($0 as? AIScanAlbumPhotoLoadError, .fileTooLarge)
        }
        XCTAssertNil(AIScanAlbumPhoto(data: data))
    }

    func testOversizeSourceIsRejectedBeforeImageMetadataOrDecoding() throws {
        XCTAssertThrowsError(try AIScanAlbumPhoto.sourceData(at: oversizedSource())) {
            XCTAssertEqual($0 as? AIScanAlbumPhotoLoadError, .fileTooLarge,
                           "A large invalid file must report size, not a decode failure.")
        }
    }

    func testLegacyPickerCannotBypassSizeLimitUsingDecodedImageAndShowsRecoverableCopy() throws {
        let url = try oversizedSource()
        let fallback = try photo().image
        for multi in [false, true] {
            for width in [320.0, 390.0] {
                let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true,
                    initialPosition: "belly", partType: .skin)
                album.loadViewIfNeeded()
                album.view.frame = CGRect(x: 0, y: 0, width: width, height: 568)
                var inspections = 0
                var registrations = 0
                album.onInspect = { _, _ in inspections += 1 }
                if multi { album.onValidatedPhoto = { _, _ in registrations += 1 } }
                album.onAnalyze = { _, _ in registrations += 1 }
                let picker = DeferredDismissalPhotoPicker()
                album.imagePickerController(picker, didFinishPickingMediaWithInfo: [.imageURL: url, .originalImage: fallback])
                picker.finishDismissal()
                album.view.layoutIfNeeded()
                XCTAssertNil(album.selectedPhoto)
                XCTAssertEqual(inspections, 0)
                XCTAssertEqual(registrations, 0)
                XCTAssertFalse(try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton).isEnabled)
                XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.select-photo") as? UIButton).isEnabled)
                let message = try XCTUnwrap(find(album.view, "aiscan.album.validation.message") as? UILabel)
                XCTAssertEqual(message.text, AIScanCameraStrings.localizedMessageKey("album.quality.file_too_large"))
                XCTAssertFalse(try XCTUnwrap(find(album.view, "aiscan.album.validation")).isHidden)
                let scroll = try XCTUnwrap(album.view.subviews.first { $0 is UIScrollView } as? UIScrollView)
                let warning = message.convert(message.bounds, to: scroll)
                XCTAssertGreaterThanOrEqual(warning.minY, scroll.bounds.minY)
                XCTAssertLessThanOrEqual(warning.maxY, scroll.bounds.maxY, "The warning must be visible without scrolling.")
                XCTAssertLessThanOrEqual(message.sizeThatFits(CGSize(width: message.bounds.width, height: .greatestFiniteMagnitude)).height,
                                         message.bounds.height + 1)
                let attachment = XCTAttachment(image: UIGraphicsImageRenderer(bounds: album.view.bounds).image {
                    album.view.layer.render(in: $0.cgContext)
                })
                attachment.name = "album-24mib-limit-\(Int(width))-\(multi ? "multi" : "single")"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }

    @available(iOS 14, *)
    func testProviderOversizeFailureRecoversAndNextValidPhotoCanRegister() async throws {
        let source = DeferredOriginalPhotoProvider(preview: try photo(width: 64, height: 64).image)
        let picker = DeferredDismissalPhotoPicker()
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true, initialPosition: "belly", partType: .skin)
        album.loadViewIfNeeded()
        var inspections = 0
        var registrations = 0
        album.onInspect = { photo, completion in
            inspections += 1
            completion(AIScanAlbumQualityReport(metadata: photo.metadata, part: .skin).measured(.zero))
        }
        album.onValidatedPhoto = { _, _ in registrations += 1 }
        album.receivePhotoSelection(from: source.provider, dismissing: picker)
        for _ in 0..<100 where !source.requested { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertTrue(source.requested)
        source.finish(url: try oversizedSource())
        picker.finishDismissal()
        let message = try XCTUnwrap(find(album.view, "aiscan.album.validation.message") as? UILabel)
        let expected = AIScanCameraStrings.localizedMessageKey("album.quality.file_too_large")
        for _ in 0..<100 where message.text != expected { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(message.text, expected)
        XCTAssertEqual(inspections, 0)
        XCTAssertEqual(registrations, 0)
        XCTAssertNil(album.selectedPhoto)
        XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.select-photo") as? UIButton).isEnabled)
        album.applySelectedPhoto(try photo())
        XCTAssertEqual(inspections, 1)
        XCTAssertEqual(registrations, 1)
        XCTAssertTrue(try XCTUnwrap(album.qualityReport).isValid)
        XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.validation")).isHidden)
    }

    func testOversizeFailureWaitsForPickerDismissalAndIsDeliveredOnlyOnce() throws {
        for loadFirst in [true, false] {
            var errors: [AIScanAlbumPhotoLoadError] = []
            let delivery = AIScanAlbumPickerDelivery { result in
                if case .failure(let error) = result { errors.append(error) }
            }
            if loadFirst { delivery.loaded(.failure(.fileTooLarge)) } else { delivery.dismissed() }
            XCTAssertTrue(errors.isEmpty)
            if loadFirst { delivery.dismissed() } else { delivery.loaded(.failure(.fileTooLarge)) }
            delivery.dismissed(); delivery.loaded(.failure(.unavailable))
            XCTAssertEqual(errors, [.fileTooLarge])
        }
    }

    func testQualityCopyExplainsPartResolutionAndPreservesSixLocales() {
        for language in ["ko", "en", "ja", "it", "sv", "th"] {
            let sizeMessage = AIScanCameraStrings.localizedMessageKey("album.quality.file_too_large", languageCode: language)
            XCTAssertTrue(sizeMessage.contains("24"))
            XCTAssertFalse(sizeMessage.contains("album."))
            for (part, minimum) in [(AISCPartType.eye, 900), (.skin, 1200), (.teeth, 1400)] {
                let report = AIScanAlbumQualityReport(metadata: AIScanAlbumMetadata(width: minimum - 1, height: minimum, bitsPerPixel: 24), part: part)
                let message = AIScanCameraStrings.albumQualityFailureMessage(for: report, isInspecting: false, analysisPosition: nil, languageCode: language)
                XCTAssertTrue(message?.contains(String(minimum)) == true)
                XCTAssertFalse(message?.contains("%d") == true)
                if language != "ko" { XCTAssertNil(message?.range(of: "[가-힣]", options: .regularExpression)) }
            }
        }
    }

    func testDetectedSizeGuidanceResolvesInEveryLocale() {
        for language in ["ko", "en", "ja", "it", "sv", "th"] {
            let requirementKey = "album.requirement.detected_size"
            let requirement = AIScanCameraStrings.localizedMessageKey(requirementKey, languageCode: language)
            XCTAssertFalse(requirement.isEmpty)
            XCTAssertNotEqual(requirement, requirementKey)
            let messages = ["album.quality.detected_size_min", "album.quality.detected_size_max"].map { key in
                let error = NSError(domain: AISCErrorDomain, code: AISCErrorCode.frameRejected.rawValue,
                    userInfo: [AISCDisplayReasonKey: key])
                let message = AIScanCameraStrings.albumDisplayMessage(for: error, partType: .teeth,
                    analysisPosition: nil, languageCode: language)
                XCTAssertEqual(message, AIScanCameraStrings.localizedMessageKey(key, languageCode: language))
                XCTAssertFalse(message.isEmpty)
                XCTAssertNotEqual(message, key)
                return message
            }
            XCTAssertNotEqual(messages[0], messages[1])
        }
    }

    func testDetectedSizeRequirementFitsAlbumCard() throws {
        for width in [320.0, 402.0] {
            let album = AIScanAlbumSelectionViewController(allowsPositionSelection: false, initialPosition: nil, partType: .eye)
            album.loadViewIfNeeded()
            album.view.frame = CGRect(x: 0, y: 0, width: width, height: 568)
            album.view.layoutIfNeeded()
            let label = try XCTUnwrap(find(album.view, "aiscan.album.empty.message") as? UILabel)
            let card = try XCTUnwrap(find(album.view, "aiscan.album.photo-card"))
            XCTAssertEqual(label.text, AIScanCameraStrings.localizedMessageKey("album.requirement.detected_size"))
            XCTAssertTrue(card.bounds.insetBy(dx: 15, dy: 0).contains(label.convert(label.bounds, to: card)))
            XCTAssertLessThanOrEqual(label.sizeThatFits(CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude)).height,
                                     label.bounds.height + 1)
            let image = UIGraphicsImageRenderer(bounds: album.view.bounds).image { album.view.layer.render(in: $0.cgContext) }
            let attachment = XCTAttachment(image: image)
            attachment.name = "album-longest-side-requirement-\(Int(width))"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testBlurRejectionBlocksSingleAndMultiPhotoRegistrationForEveryAlbumPart() throws {
        for part in [AISCPartType.eye, .teeth, .skin] {
            for multi in [false, true] {
                let album = AIScanAlbumSelectionViewController(allowsPositionSelection: part == .skin,
                    initialPosition: part == .skin ? "belly" : nil, partType: part)
                album.loadViewIfNeeded()
                var registered = 0
                if multi { album.onValidatedPhoto = { _, _ in registered += 1 } }
                album.onAnalyze = { _, _ in registered += 1 }
                let error = NSError(domain: AISCErrorDomain, code: AISCErrorCode.frameRejected.rawValue,
                    userInfo: [AISCDisplayReasonKey: "초점을 잘 맞춰 주세요."])
                album.onInspect = { photo, completion in
                    completion(AIScanAlbumQualityReport(metadata: photo.metadata, part: part)
                        .measured(nil, issue: "detect", error: error))
                }
                album.applySelectedPhoto(try photo(width: 1400, height: 1400))
                XCTAssertEqual(registered, 0)
                XCTAssertFalse(try XCTUnwrap(album.qualityReport).isValid)
                let analyze = try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton)
                XCTAssertFalse(analyze.isEnabled)
                let message = try XCTUnwrap(find(album.view, "aiscan.album.validation.message") as? UILabel)
                XCTAssertEqual(message.attributedText?.string,
                    AIScanCameraStrings.localizedMessageKey("초점이 잘 맞는 선명한 사진을 선택해 주세요."))
            }
        }
    }

    func testSkinCannotRegisterUntilContentInspectionSucceeds() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true,
            initialPosition: "belly", partType: .skin)
        album.loadViewIfNeeded()
        let selected = try photo()
        var finish: ((AIScanAlbumQualityReport) -> Void)?
        var registered = 0
        album.onInspect = { _, completion in finish = completion }
        album.onValidatedPhoto = { _, _ in registered += 1 }
        album.applySelectedPhoto(selected)
        XCTAssertEqual(registered, 0)
        XCTAssertFalse(try XCTUnwrap(album.qualityReport).isValid)
        let error = NSError(domain: AISCErrorDomain, code: AISCErrorCode.frameRejected.rawValue,
            userInfo: [AISCDisplayReasonKey: "피부를 촬영해 주세요."])
        try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .skin)
            .measured(nil, issue: "detect", error: error))
        XCTAssertEqual(registered, 0)
        XCTAssertFalse(try XCTUnwrap(album.qualityReport).isValid)
        album.applySelectedPhoto(selected)
        try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .skin).measured(.zero))
        XCTAssertEqual(registered, 1)
        XCTAssertTrue(try XCTUnwrap(album.qualityReport).isValid)
    }

    private func photo(width: Int = 1200, height: Int = 1200) throws -> AIScanAlbumPhoto {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        return try XCTUnwrap(AIScanAlbumPhoto(data: renderer.jpegData(withCompressionQuality: 0.9) {
            UIColor.brown.setFill(); $0.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }))
    }

    func testJPEGSourceIs24BitsEvenIfDecoderUses32BitStorage() throws {
        let selected = try photo()
        XCTAssertEqual(selected.metadata.bitsPerPixel, 24)
        XCTAssertTrue(AIScanAlbumQualityReport(metadata: selected.metadata, part: .skin).originalIsValid)
        XCTAssertFalse(AIScanAlbumQualityReport(metadata: selected.metadata, part: .skin).isValid)
    }

    func testIndexedPNGRemainsLowBitsAfterDecoding() throws {
        let palette: [UInt8] = [0, 0, 0, 255, 0, 0]
        let color = try XCTUnwrap(palette.withUnsafeBufferPointer {
            CGColorSpace(indexedBaseSpace: CGColorSpaceCreateDeviceRGB(), last: 1, colorTable: $0.baseAddress!)
        })
        let data = Data(repeating: 1, count: 1200 * 1200)
        let provider = try XCTUnwrap(CGDataProvider(data: data as CFData))
        let image = try XCTUnwrap(CGImage(width: 1200, height: 1200, bitsPerComponent: 8,
            bitsPerPixel: 8, bytesPerRow: 1200, space: color, bitmapInfo: [], provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let encoded = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(encoded, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let selected = try XCTUnwrap(AIScanAlbumPhoto(data: encoded as Data))
        XCTAssertLessThanOrEqual(try XCTUnwrap(selected.metadata.bitsPerPixel), 8)
        XCTAssertFalse(AIScanAlbumQualityReport(metadata: selected.metadata, part: .skin).isValid)
    }

    func testHEICSourceMetadataIsReadWithoutTreatingFileSizeAsBits() throws {
        let source = try photo()
        let encoded = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(encoded, "public.heic" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(source.image.cgImage), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let selected = try XCTUnwrap(AIScanAlbumPhoto(data: encoded as Data))
        XCTAssertEqual(selected.metadata.width, 1200)
        XCTAssertEqual(selected.metadata.height, 1200)
        XCTAssertEqual(selected.metadata.bitsPerPixel, 24)
    }

    func testEyeAnalysisStaysDisabledUntilDetectedLongSidePasses() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: false, initialPosition: nil, partType: .eye)
        album.loadViewIfNeeded()
        var finish: ((AIScanAlbumQualityReport) -> Void)?
        let selected = try photo()
        album.onInspect = { _, completion in finish = completion }
        album.applySelectedPhoto(selected)
        let analyze = try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton)
        XCTAssertFalse(analyze.isEnabled)
        let error = NSError(domain: AISCErrorDomain, code: AISCErrorCode.frameRejected.rawValue,
                            userInfo: [AISCDisplayReasonKey: "album.quality.detected_size_min"])
        try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .eye).measured(nil, error: error))
        XCTAssertFalse(analyze.isEnabled)
        XCTAssertNil(album.qualityReport?.detectedSize)
        XCTAssertNil(find(album.view, "aiscan.album.quality.detect_height"))
        XCTAssertFalse(try XCTUnwrap(find(album.view, "aiscan.album.validation")).isHidden)
        let background = try XCTUnwrap(analyze.layer.sublayers?.first {
            $0.name == "aiscan.album.analyze-background"
        } as? CAShapeLayer)
        XCTAssertEqual(background.fillColor, AIScanReferenceTheme.resolvedCGColor(
            AIScanReferenceTheme.photoAction, traits: album.traitCollection
        ), "A rejected image must visibly disable the analysis action.")
        album.applySelectedPhoto(selected)
        try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .eye).measured(CGSize(width: 270, height: 100)))
        XCTAssertTrue(analyze.isEnabled)
    }

    func testOldInspectionCannotApproveANewerPhoto() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: false, initialPosition: nil, partType: .eye)
        album.loadViewIfNeeded()
        var finish: ((AIScanAlbumQualityReport) -> Void)?
        album.onInspect = { _, completion in finish = completion }
        let selected = try photo()
        album.applySelectedPhoto(selected)
        let old = try XCTUnwrap(finish)
        album.applySelectedPhoto(try photo(width: 899, height: 1200))
        old(AIScanAlbumQualityReport(metadata: selected.metadata, part: .eye).measured(CGSize(width: 400, height: 400)))
        XCTAssertEqual(album.qualityReport?.metadata.width, 899)
        XCTAssertFalse(try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton).isEnabled)
    }

    func testInspectionCompletingAfterCloseCannotEnableAnalysis() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: false, initialPosition: nil, partType: .eye)
        album.loadViewIfNeeded()
        var finish: ((AIScanAlbumQualityReport) -> Void)?
        album.onInspect = { _, completion in finish = completion }
        let selected = try photo()
        album.applySelectedPhoto(selected)
        let close = try XCTUnwrap(find(album.view, "aiscan.album.close") as? UIButton)
        var didClose = false
        album.onClose = { didClose = true }
        let action = try XCTUnwrap(close.actions(forTarget: album, forControlEvent: .touchUpInside)?.first)
        // This package test has no app event loop; invoke the button's registered target.
        _ = album.perform(NSSelectorFromString(action))
        XCTAssertTrue(didClose)
        XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.checking")).isHidden)
        try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .eye).measured(CGSize(width: 400, height: 400)))
        XCTAssertFalse(try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton).isEnabled)
    }

    func testActionableGuidanceRemainsReadableOnSmallPhone() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: false, initialPosition: nil, partType: .teeth)
        album.loadViewIfNeeded()
        album.view.frame = CGRect(x: 0, y: 0, width: 320, height: 568)
        album.applySelectedPhoto(try photo(width: 1399, height: 1400))
        album.view.layoutIfNeeded()
        let label = try XCTUnwrap(find(album.view, "aiscan.album.validation.message") as? UILabel)
        XCTAssertEqual(label.text, String(format: AIScanCameraStrings.localizedMessageKey("album.quality.resolution_required"), 1400))
        XCTAssertNil(find(album.view, "aiscan.album.quality"))
        let scroll = try XCTUnwrap(album.view.subviews.first { $0 is UIScrollView } as? UIScrollView)
        XCTAssertGreaterThanOrEqual(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertLessThanOrEqual(label.convert(label.bounds, to: scroll).maxY, scroll.contentSize.height)
        XCTAssertLessThanOrEqual(label.sizeThatFits(CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude)).height,
                                 label.bounds.height + 1)
        let image = UIGraphicsImageRenderer(bounds: album.view.bounds).image { album.view.layer.render(in: $0.cgContext) }
        let attachment = XCTAttachment(image: image)
        attachment.name = "album-user-guidance-without-metrics"
        attachment.lifetime = .keepAlways
        add(attachment)
        album.view.frame.size.height = 320
        album.view.setNeedsLayout()
        album.view.layoutIfNeeded()
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height, "A short viewport must scroll instead of clipping guidance.")
    }
    func testFixedFrameFillsAndCenterCropsEveryPhotoShape() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true, initialPosition: "belly")
        album.loadViewIfNeeded()
        album.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        let preview = try XCTUnwrap(find(album.view, "aiscan.album.preview") as? UIImageView)
        for (width, height) in [(1800, 1200), (1200, 1200), (1200, 1300), (2400, 300)] {
            let selected = try photo(width: width, height: height)
            album.applySelectedPhoto(selected)
            album.view.layoutIfNeeded()
            XCTAssertEqual(preview.bounds.width, 350, accuracy: 0.5)
            XCTAssertEqual(preview.bounds.height, 380, accuracy: 0.5,
                           "Changing photos must not resize the frame.")
            XCTAssertEqual(preview.contentMode, .scaleAspectFill)
            XCTAssertTrue(preview.clipsToBounds)
            XCTAssertTrue(preview.image === selected.image)
            let card = try XCTUnwrap(find(album.view, "aiscan.album.photo-card"))
            XCTAssertEqual(preview.frame, card.bounds)
            XCTAssertEqual(card.layer.bounds, preview.bounds)
            XCTAssertEqual(card.layer.borderWidth, 1)
            XCTAssertFalse(card.layer.sublayers?.contains { $0.name == "aiscan.album.photo-border" } ?? false,
                           "A separate border path must not retain the previous photo's size.")
        }
    }

    func testFixedFrameCropsPreviewAndPreservesFullAnalysisPhoto() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true, initialPosition: "belly")
        album.loadViewIfNeeded()
        album.onInspect = { photo, completion in
            completion(AIScanAlbumQualityReport(metadata: photo.metadata, part: .skin).measured(.zero))
        }
        album.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        let selected = try photo(width: 1200, height: 3600)
        album.applySelectedPhoto(selected)
        album.view.layoutIfNeeded()
        let preview = try XCTUnwrap(find(album.view, "aiscan.album.preview") as? UIImageView)
        XCTAssertEqual(preview.bounds.height, 380, accuracy: 0.5)
        XCTAssertEqual(preview.contentMode, .scaleAspectFill, "Overflow is cropped in the preview only.")
        XCTAssertTrue(preview.clipsToBounds)
        var analyzedImage: UIImage?
        album.onAnalyze = { image, _ in analyzedImage = image }
        let analyze = try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton)
        XCTAssertTrue(analyze.isEnabled)
        let action = try XCTUnwrap(analyze.actions(forTarget: album, forControlEvent: .touchUpInside)?.first)
        _ = album.perform(NSSelectorFromString(action))
        XCTAssertTrue(analyzedImage === selected.image, "The full original must reach analysis, without preview cropping.")
        XCTAssertEqual(analyzedImage?.size, CGSize(width: 1200, height: 3600))
    }

    func testPreviewReflowsForSmallViewportAndKeepsActionsScrollable() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true, initialPosition: "belly")
        album.loadViewIfNeeded()
        album.view.frame = CGRect(x: 0, y: 0, width: 320, height: 568)
        album.applySelectedPhoto(try photo(width: 1200, height: 3600))
        album.view.layoutIfNeeded()
        let preview = try XCTUnwrap(find(album.view, "aiscan.album.preview") as? UIImageView)
        XCTAssertEqual(preview.bounds.height, 340.8, accuracy: 0.5)
        let scroll = try XCTUnwrap(album.view.subviews.first { $0 is UIScrollView } as? UIScrollView)
        let analyze = try XCTUnwrap(find(album.view, "aiscan.album.analyze"))
        XCTAssertLessThanOrEqual(analyze.frame.maxY, album.view.bounds.height)
        XCTAssertGreaterThanOrEqual(analyze.frame.minY, scroll.frame.maxY)
        album.view.frame.size = CGSize(width: 568, height: 320)
        album.view.setNeedsLayout()
        album.view.layoutIfNeeded()
        XCTAssertEqual(preview.bounds.width, 528, accuracy: 0.5)
        XCTAssertEqual(preview.bounds.height, 192, accuracy: 0.5)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
    }

    func testFixedFramePreservesEXIFDisplayOrientation() throws {
        let source = try photo(width: 1300, height: 1200)
        for orientation in [UIImage.Orientation.right, .left, .rightMirrored, .leftMirrored] {
            let image = UIImage(cgImage: try XCTUnwrap(source.image.cgImage), scale: 1, orientation: orientation)
            let selected = AIScanAlbumPhoto(image: image)
            let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true, initialPosition: "belly")
            album.loadViewIfNeeded()
            album.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
            album.applySelectedPhoto(selected)
            album.view.layoutIfNeeded()
            let preview = try XCTUnwrap(find(album.view, "aiscan.album.preview") as? UIImageView)
            XCTAssertEqual(preview.bounds.height, 380, accuracy: 0.5)
            XCTAssertEqual(preview.image?.imageOrientation, orientation)
            XCTAssertTrue(preview.image === image)
        }
    }

    func testPartSpecificOriginalResolutionBoundaries() {
        for (part, minimum) in [(AISCPartType.skin, 1200), (.eye, 900), (.teeth, 1400)] {
            let valid = AIScanAlbumMetadata(width: minimum, height: minimum, bitsPerPixel: 24)
            XCTAssertTrue(AIScanAlbumQualityReport(metadata: valid, part: part).originalIsValid)
            for size in [(minimum - 1, minimum), (minimum, minimum - 1)] {
                let low = AIScanAlbumMetadata(width: size.0, height: size.1, bitsPerPixel: 24)
                XCTAssertFalse(AIScanAlbumQualityReport(metadata: low, part: part).originalIsValid)
            }
        }
    }

    func testEyeAndTeethUseTheCoreSizeDecision() {
        let metadata = AIScanAlbumMetadata(width: 2000, height: 2000, bitsPerPixel: 24)
        for part in [AISCPartType.eye, .teeth] {
            let report = AIScanAlbumQualityReport(metadata: metadata, part: part)
            XCTAssertFalse(report.isValid)
            for size in [CGSize(width: 270, height: 270), CGSize(width: 250, height: 100),
                         CGSize(width: 100, height: 250), CGSize(width: 3001, height: 270)] {
                XCTAssertTrue(report.measured(size).isValid, "\(part): \(size)")
            }
            for size in [CGSize(width: CGFloat.nan, height: 270),
                         CGSize(width: 270, height: CGFloat.infinity), CGSize(width: 270, height: 0),
                         CGSize(width: -1, height: 270)] {
                XCTAssertFalse(report.measured(size).isValid, "\(part): \(size)")
            }
            for reason in ["album.quality.detected_size_min", "album.quality.detected_size_max"] {
                let error = NSError(domain: AISCErrorDomain, code: AISCErrorCode.frameRejected.rawValue,
                                    userInfo: [AISCDisplayReasonKey: reason])
                XCTAssertFalse(report.measured(nil, error: error).isValid)
            }
        }
    }

    func testTeethAnalysisAccepts270PixelLongSideInEitherOrientation() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: false, initialPosition: nil, partType: .teeth)
        album.loadViewIfNeeded()
        let selected = try photo(width: 1400, height: 1400)
        var finish: ((AIScanAlbumQualityReport) -> Void)?
        album.onInspect = { _, completion in finish = completion }
        let analyze = try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton)
        for size in [CGSize(width: 270, height: 100), CGSize(width: 100, height: 270)] {
            album.applySelectedPhoto(selected)
            XCTAssertFalse(analyze.isEnabled)
            try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .teeth).measured(size))
            XCTAssertTrue(analyze.isEnabled)
        }
    }

    func testUnknownAndInsufficientSourceBitsNeverPass() {
        for bits in [nil, 4, 8, 16, 23] as [Int?] {
            let metadata = AIScanAlbumMetadata(width: 1200, height: 1200, bitsPerPixel: bits)
            XCTAssertFalse(AIScanAlbumQualityReport(metadata: metadata, part: .skin).isValid)
        }
        for bits in [24, 32, 48] {
            let metadata = AIScanAlbumMetadata(width: 1200, height: 1200, bitsPerPixel: bits)
            XCTAssertTrue(AIScanAlbumQualityReport(metadata: metadata, part: .skin).measured(.zero).isValid)
        }
    }

    func testPNGMetadataComesFromFileAndNotDecodedRGBAStorage() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1200), format: format)
        let data = renderer.pngData { _ in UIColor.red.setFill(); UIBezierPath(rect: CGRect(x: 0, y: 0, width: 1200, height: 1200)).fill() }
        let photo = try XCTUnwrap(AIScanAlbumPhoto(data: data))
        XCTAssertEqual(photo.metadata.width, 1200)
        XCTAssertEqual(photo.metadata.height, 1200)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(photo.metadata.bitsPerPixel), 24)
        let unknown = AIScanAlbumPhoto(image: photo.image)
        XCTAssertNil(unknown.metadata.bitsPerPixel)
        XCTAssertFalse(AIScanAlbumQualityReport(metadata: unknown.metadata, part: .skin).isValid)
    }

    func testApplePNGPrefixDoesNotShiftTheSourceBitDepthReading() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let source = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1200), format: format).pngData {
            UIColor.brown.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 1200, height: 1200))
        }
        // Apple's PNG optimizer inserts CgBI before IHDR. No animal photo is embedded.
        let prefix = Data([0, 0, 0, 4, 67, 103, 66, 73, 80, 0, 32, 6, 44, 184, 119, 102])
        var data = Data(source.prefix(8))
        data.append(prefix)
        data.append(source.dropFirst(8))
        let metadata = try XCTUnwrap(AIScanAlbumMetadata(data: data))
        XCTAssertEqual(metadata.width, 1200)
        XCTAssertEqual(metadata.height, 1200)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(metadata.bitsPerPixel), 24)
    }

    func testSkinRequiresClassificationWithoutSubjectSizeMeasurement() {
        let metadata = AIScanAlbumMetadata(width: 1200, height: 1200, bitsPerPixel: 24)
        let report = AIScanAlbumQualityReport(metadata: metadata, part: .skin)
        XCTAssertFalse(report.isValid)
        XCTAssertTrue(report.requiresInspection)
        XCTAssertFalse(report.requiresDetection)
        XCTAssertTrue(report.measured(.zero).isValid)
        XCTAssertFalse(report.measured(.zero, issue: "detect").isValid)
    }
    private func find(_ view: UIView, _ identifier: String) -> UIView? {
        if view.accessibilityIdentifier == identifier { return view }
        return view.subviews.lazy.compactMap { self.find($0, identifier) }.first
    }

    func testPhotoCollectionWaitsForSystemPickerDismissalAndIgnoresCompletionAfterClose() throws {
        let fixtureDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("tmp")
        try FileManager.default.createDirectory(at: fixtureDirectory, withIntermediateDirectories: true)
        let fixtureURL = fixtureDirectory.appendingPathComponent("picker-dismissal.jpg")
        let fixture = try photo(width: 1200, height: 1200).image
        try XCTUnwrap(fixture.jpegData(compressionQuality: 0.9)).write(to: fixtureURL)
        defer { try? FileManager.default.removeItem(at: fixtureURL) }
        for closeBeforeDismissal in [false, true] {
            let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true, initialPosition: "belly")
            album.loadViewIfNeeded()
            album.onInspect = { photo, completion in
                completion(AIScanAlbumQualityReport(metadata: photo.metadata, part: .skin).measured(.zero))
            }
            let picker = DeferredDismissalPhotoPicker()
            let analyze = try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton)
            XCTAssertFalse(analyze.isHidden, "Single-photo mode retains its explicit analysis action.")
            var approvals = 0
            album.onValidatedPhoto = { _, _ in approvals += 1 }
            XCTAssertTrue(analyze.isHidden, "Collection automatically advances to review after validation.")
            XCTAssertFalse(analyze.isEnabled)
            album.imagePickerController(picker, didFinishPickingMediaWithInfo: [.imageURL: fixtureURL])
            XCTAssertTrue(picker.dismissalRequested)
            XCTAssertNil(album.selectedPhoto)
            XCTAssertEqual(approvals, 0)
            XCTAssertFalse(try XCTUnwrap(find(album.view, "aiscan.album.checking")).isHidden)
            if closeBeforeDismissal {
                let close = try XCTUnwrap(find(album.view, "aiscan.album.close") as? UIButton)
                for action in close.actions(forTarget: album, forControlEvent: .touchUpInside) ?? [] {
                    album.perform(NSSelectorFromString(action), with: close)
                }
            }
            picker.finishDismissal()
            XCTAssertEqual(approvals, closeBeforeDismissal ? 0 : 1)
            XCTAssertEqual(album.selectedPhoto == nil, closeBeforeDismissal)
        }
    }

    func testInspectionDisablesConflictingActionsWhileKeepingCloseAvailable() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true, initialPosition: "belly", partType: .eye)
        album.loadViewIfNeeded()
        let selected = try photo(width: 1200, height: 1200)
        var finish: ((AIScanAlbumQualityReport) -> Void)?
        album.onInspect = { _, completion in finish = completion }
        album.applySelectedPhoto(selected)
        for id in ["aiscan.album.select-photo", "aiscan.album.area.ear", "aiscan.album.analyze"] {
            XCTAssertFalse(try XCTUnwrap(find(album.view, id) as? UIButton).isEnabled)
        }
        XCTAssertFalse(try XCTUnwrap(find(album.view, "aiscan.album.photo-card")).isUserInteractionEnabled)
        XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.close") as? UIButton).isEnabled)
        let ear = try XCTUnwrap(find(album.view, "aiscan.album.area.ear") as? UIButton)
        for action in ear.actions(forTarget: album, forControlEvent: .touchUpInside) ?? [] {
            album.perform(NSSelectorFromString(action), with: ear)
        }
        try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .eye).measured(CGSize(width: 270, height: 270)))
        XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.select-photo") as? UIButton).isEnabled)
        var position: String?
        album.onAnalyze = { _, value in position = value }
        let analyze = try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton)
        for action in analyze.actions(forTarget: album, forControlEvent: .touchUpInside) ?? [] {
            album.perform(NSSelectorFromString(action), with: analyze)
        }
        XCTAssertEqual(position, "belly", "A pending inspection must not allow the selected part to change.")
    }

    func testPickerDeliveryJoinsLoadingAndDismissalInEitherOrderOnlyOnce() throws {
        let selected = try photo()
        for loadFirst in [true, false] {
            var results: [Result<AIScanAlbumPhoto, AIScanAlbumPhotoLoadError>] = []
            let delivery = AIScanAlbumPickerDelivery { results.append($0) }
            if loadFirst { delivery.loaded(.success(selected)) } else { delivery.dismissed() }
            XCTAssertTrue(results.isEmpty)
            if loadFirst { delivery.dismissed() } else { delivery.loaded(.success(selected)) }
            delivery.dismissed(); delivery.loaded(.failure(.unavailable))
            XCTAssertEqual(results.count, 1)
            XCTAssertEqual(try results[0].get().metadata.width, 1200)
        }
    }

    @available(iOS 14, *)
    func testSlowOriginalShowsPreviewWithoutApprovingThumbnailAndLoadsBeforeDismissal() async throws {
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("tmp")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("slow-original.jpg")
        try XCTUnwrap(try photo().image.jpegData(compressionQuality: 0.9)).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let thumbnail = try photo(width: 64, height: 64).image
        let source = DeferredOriginalPhotoProvider(preview: thumbnail)
        let picker = DeferredDismissalPhotoPicker()
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true, initialPosition: "belly")
        album.loadViewIfNeeded()
        album.onInspect = { photo, completion in
            completion(AIScanAlbumQualityReport(metadata: photo.metadata, part: .skin).measured(.zero))
        }
        var approved: UIImage?
        album.onValidatedPhoto = { image, _ in approved = image }
        album.receivePhotoSelection(from: source.provider, dismissing: picker)
        let preview = try XCTUnwrap(find(album.view, "aiscan.album.preview") as? UIImageView)
        for _ in 0..<100 where !source.requested || preview.image == nil { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertTrue(source.requested, "The original request starts before picker dismissal completes.")
        XCTAssertTrue(picker.dismissalRequested)
        XCTAssertNotNil(preview.image)
        XCTAssertNil(album.selectedPhoto)
        XCTAssertNil(approved, "A thumbnail must never pass quality checks or be uploaded.")
        XCTAssertEqual((find(album.view, "aiscan.album.checking") as? UILabel)?.text,
            AIScanCameraStrings.localizedMessageKey("album.quality.loading"))
        source.finish(url: url)
        picker.finishDismissal()
        for _ in 0..<100 where approved == nil { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(approved?.cgImage?.width, 1200)
        XCTAssertEqual(album.selectedPhoto?.metadata.bitsPerPixel, 24)
    }

    @available(iOS 14, *)
    func testLoadingTimeoutUnlocksActionsAndIgnoresLateOriginal() async throws {
        let source = DeferredOriginalPhotoProvider(preview: try photo(width: 64, height: 64).image)
        let picker = DeferredDismissalPhotoPicker()
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: true, initialPosition: "belly", photoLoadingTimeout: 0.05)
        album.loadViewIfNeeded()
        var approvals = 0
        album.onValidatedPhoto = { _, _ in approvals += 1 }
        album.receivePhotoSelection(from: source.provider, dismissing: picker)
        picker.finishDismissal()
        let select = try XCTUnwrap(find(album.view, "aiscan.album.select-photo") as? UIButton)
        for _ in 0..<100 where !select.isEnabled { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertTrue(select.isEnabled)
        XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.checking")).isHidden)
        XCTAssertEqual((find(album.view, "aiscan.album.validation.message") as? UILabel)?.text,
            AIScanCameraStrings.localizedMessageKey("album.quality.load_timeout"))
        source.finish(url: nil)
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertNil(album.selectedPhoto)
        XCTAssertEqual(approvals, 0)
    }

    func testInspectionTimeoutOffersRetryAndRejectsLateSuccess() async throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: false, initialPosition: nil,
            partType: .eye, photoInspectionTimeout: 0.05)
        album.loadViewIfNeeded()
        let selected = try photo()
        var finish: ((AIScanAlbumQualityReport) -> Void)?
        album.onInspect = { _, completion in finish = completion }
        let funnel = AIScanFunnel()
        var outcomes: [AIScanOutcome] = []
        funnel.observer = { outcomes.append($0) }
        album.onInspectionRetryableError = { funnel.retry($0) }
        album.onPhotoAccepted = { funnel.captured() }
        album.onQualityRejected = { funnel.quality() }
        var approvals = 0
        album.onValidatedPhoto = { _, _ in approvals += 1 }
        album.applySelectedPhoto(selected)
        for _ in 0..<100 where album.qualityReport?.inspectionError == nil { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertEqual(album.qualityReport?.inspectionError?.code, AISCErrorCode.requestTimedOut.rawValue)
        XCTAssertFalse(try XCTUnwrap(find(album.view, "aiscan.album.retry-inspection")).isHidden)
        XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.select-photo") as? UIButton).isEnabled)
        try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .eye).measured(CGSize(width: 270, height: 270)))
        XCTAssertFalse(album.qualityReport?.isValid == true)
        XCTAssertEqual(approvals, 0)
        XCTAssertTrue(outcomes.isEmpty)
        album.applySelectedPhoto(selected)
        try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .eye).measured(CGSize(width: 270, height: 270)))
        XCTAssertEqual(approvals, 1)
        funnel.complete()
        XCTAssertEqual(outcomes.count, 1)
        XCTAssertEqual(outcomes.first?.events.map { $0.eventName }, ["SCAN_RETRYABLE_ERROR", "CAPTURE_COMPLETED"])
        XCTAssertEqual(outcomes.first?.events.first?.errorCode, "REQUEST_TIMEOUT")
        XCTAssertNil(outcomes.first?.error)
    }

    func testSmallSelectedPhotoCannotStartAnalysis() throws {
        let album = AIScanAlbumSelectionViewController(
            allowsPositionSelection: true, initialPosition: "belly"
        )
        album.loadViewIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 400), format: format).image {
            UIColor.brown.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
        }
        album.imagePickerController(UIImagePickerController(), didFinishPickingMediaWithInfo: [
            .originalImage: image,
        ])
        let analyze = try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton)
        XCTAssertFalse(analyze.isEnabled, "A low-resolution album photo must not start diagnosis.")
    }

    func testQualityMeasurementsRemainInternalAcrossInspectionStates() throws {
        let album = AIScanAlbumSelectionViewController(
            allowsPositionSelection: false, initialPosition: nil, partType: .eye
        )
        album.loadViewIfNeeded()
        let checking = try XCTUnwrap(find(album.view, "aiscan.album.checking") as? UILabel)
        XCTAssertTrue(checking.isHidden)
        var finish: ((AIScanAlbumQualityReport) -> Void)?
        let selected = try photo()
        album.onInspect = { _, completion in finish = completion }
        album.applySelectedPhoto(selected)
        XCTAssertFalse(checking.isHidden)
        XCTAssertEqual(checking.text, AIScanCameraStrings.localizedMessageKey("album.quality.checking"))
        XCTAssertNil(find(album.view, "aiscan.album.quality"))
        try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .eye).measured(
            CGSize(width: 50, height: 50), issue: "detect"))
        XCTAssertTrue(checking.isHidden)
        XCTAssertEqual(album.qualityReport?.metadata.width, 1200)
        XCTAssertEqual(album.qualityReport?.detectedSize?.width, 50)
        XCTAssertNil(find(album.view, "aiscan.album.quality.detect_width"))
        XCTAssertFalse(try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton).isEnabled)
        album.applySelectedPhoto(selected)
        try XCTUnwrap(finish)(AIScanAlbumQualityReport(metadata: selected.metadata, part: .eye).measured(CGSize(width: 400, height: 400)))
        XCTAssertTrue(checking.isHidden)
        XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton).isEnabled)
        XCTAssertNil(find(album.view, "aiscan.album.quality"))
    }

    func testSmallPhotoShowsOnlyActionableGuidance() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: false, initialPosition: nil, partType: .eye)
        album.loadViewIfNeeded()
        album.applySelectedPhoto(try photo(width: 400, height: 400))
        let message = try XCTUnwrap(find(album.view, "aiscan.album.validation.message") as? UILabel)
        XCTAssertEqual(message.text, String(format: AIScanCameraStrings.localizedMessageKey("album.quality.resolution_required"), 900))
        XCTAssertFalse(message.superview!.isHidden)
        XCTAssertNil(find(album.view, "aiscan.album.quality.width"))
        let report = try XCTUnwrap(album.qualityReport)
        XCTAssertEqual(AIScanCameraStrings.albumQualityFailureMessage(for: report, isInspecting: false,
            analysisPosition: nil, languageCode: "ko"), "이미지 해상도가 낮습니다. 가로와 세로가 각각 900px 이상인 사진을 선택해 주세요.")
    }

    func testQualityGuidanceNamesTheActualBodyPartAndClearsAfterAnotherPhotoPasses() throws {
        for (part, expected) in [(AISCPartType.eye, "눈이 더 크게 나온 사진을 선택해 주세요."),
                                 (.teeth, "치아가 더 크게 나온 사진을 선택해 주세요.")] {
            let album = AIScanAlbumSelectionViewController(allowsPositionSelection: false, initialPosition: nil, partType: part)
            album.loadViewIfNeeded()
            let photo = try photo(width: 1600, height: 1600)
            album.onInspect = { _, completion in
                let error = NSError(domain: AISCErrorDomain, code: AISCErrorCode.frameRejected.rawValue,
                                    userInfo: [AISCDisplayReasonKey: "move_closer"])
                completion(AIScanAlbumQualityReport(metadata: photo.metadata, part: part).measured(nil, error: error))
            }
            album.applySelectedPhoto(photo)
            XCTAssertEqual(AIScanCameraStrings.albumQualityFailureMessage(for: try XCTUnwrap(album.qualityReport),
                isInspecting: false, analysisPosition: nil, languageCode: "ko"), expected)
            album.onInspect = { _, completion in
                completion(AIScanAlbumQualityReport(metadata: photo.metadata, part: part).measured(CGSize(width: 500, height: 500)))
            }
            album.applySelectedPhoto(photo)
            XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.validation")).isHidden)
            XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton).isEnabled)
        }
    }

    func testInspectionServiceFailureDoesNotTellTheUserToReplaceThePhoto() throws {
        let album = AIScanAlbumSelectionViewController(allowsPositionSelection: false, initialPosition: nil, partType: .eye)
        album.loadViewIfNeeded()
        let photo = try photo()
        let error = NSError(domain: AISCErrorDomain, code: 200, userInfo: [AISCDisplayReasonKey: "network_unavailable_internal"])
        album.onInspect = { _, completion in
            completion(AIScanAlbumQualityReport(metadata: photo.metadata, part: .eye).measured(nil, issue: "detect", error: error))
        }
        album.applySelectedPhoto(photo)
        let message = AIScanCameraStrings.albumQualityFailureMessage(for: try XCTUnwrap(album.qualityReport),
            isInspecting: false, analysisPosition: nil, languageCode: "ko")
        XCTAssertEqual(message, "인터넷 연결이 원활하지 않아요. 연결을 확인한 뒤 다시 시도해 주세요.")
        XCTAssertNil(find(album.view, "aiscan.album.quality.detect_width"))
        XCTAssertEqual(error.userInfo[AISCDisplayReasonKey] as? String, "network_unavailable_internal")
        XCTAssertEqual(error.code, 200, "Preserve the developer's diagnostic error.")
        let retry = try XCTUnwrap(find(album.view, "aiscan.album.retry-inspection") as? UIButton)
        XCTAssertFalse(retry.isHidden, "A service failure must offer a retry without choosing the photo again.")
        var retriedSamePhoto = false
        album.onInspect = { selected, completion in
            retriedSamePhoto = selected.image === photo.image
            completion(AIScanAlbumQualityReport(metadata: selected.metadata, part: .eye).measured(CGSize(width: 400, height: 400)))
        }
        let action = try XCTUnwrap(retry.actions(forTarget: album, forControlEvent: .touchUpInside)?.first)
        _ = album.perform(NSSelectorFromString(action))
        XCTAssertTrue(retriedSamePhoto)
        XCTAssertTrue(retry.isHidden)
        XCTAssertTrue(try XCTUnwrap(find(album.view, "aiscan.album.analyze") as? UIButton).isEnabled)
    }

    func testAllLanguagesOfferUserGuidanceWithoutCodesForEveryQualityFailure() {
        let original = AIScanAlbumMetadata(width: 1800, height: 1800, bitsPerPixel: 24)
        let sizeError = NSError(domain: AISCErrorDomain, code: AISCErrorCode.frameRejected.rawValue,
                                userInfo: [AISCDisplayReasonKey: "album.quality.detected_size_min"])
        var reports = [
            AIScanAlbumQualityReport(metadata: AIScanAlbumMetadata(width: 400, height: 400, bitsPerPixel: 24), part: .eye),
            AIScanAlbumQualityReport(metadata: AIScanAlbumMetadata(width: 1800, height: 1800, bitsPerPixel: 8), part: .skin),
            AIScanAlbumQualityReport(metadata: AIScanAlbumMetadata(width: 1800, height: 1800, bitsPerPixel: nil), part: .skin),
            AIScanAlbumQualityReport(metadata: original, part: .eye).measured(nil, issue: "detect"),
            AIScanAlbumQualityReport(metadata: original, part: .teeth).measured(nil, error: sizeError),
            AIScanAlbumQualityReport(metadata: original, part: .eye).measured(nil, issue: "detect", error: NSError(domain: AISCErrorDomain, code: 202)),
        ]
        for part in [AISCPartType.eye, .teeth, .skin] {
            let error = NSError(domain: AISCErrorDomain, code: AISCErrorCode.frameRejected.rawValue,
                userInfo: [AISCDisplayReasonKey: "초점을 잘 맞춰 주세요."])
            reports.append(AIScanAlbumQualityReport(metadata: original, part: part)
                .measured(nil, issue: "detect", error: error))
        }
        for language in ["ko", "en", "ja", "it", "sv", "th"] {
            for report in reports {
                let message = AIScanCameraStrings.albumQualityFailureMessage(for: report, isInspecting: false,
                    analysisPosition: nil, languageCode: language)
                XCTAssertNotNil(message)
                for term in ["AISC-", "PRE_", "album.", "photo.color_quality", "bpp", "BBOX"] {
                    XCTAssertFalse(message?.contains(term) == true, "\(language): \(message ?? "")")
                }
                if language != "ko" {
                    XCTAssertNil(message?.range(of: "[가-힣]", options: .regularExpression),
                        "\(language) must not expose Korean guidance: \(message ?? "")")
                }
                if report.inspectionError?.userInfo[AISCDisplayReasonKey] as? String == "초점을 잘 맞춰 주세요." {
                    XCTAssertEqual(message, AIScanCameraStrings.localizedMessageKey(
                        "초점이 잘 맞는 선명한 사진을 선택해 주세요.", languageCode: language))
                }
            }
            let partGuidance: [(AISCPartType, String?, String, String)] = [
                (.eye, nil, "눈을 촬영해 주세요.", "눈이 잘 보이는 사진을 선택해 주세요."),
                (.teeth, nil, "치아를 촬영해 주세요.", "치아가 잘 보이는 사진을 선택해 주세요."),
                (.skin, "ear", "귀를 촬영해 주세요.", "귀가 잘 보이는 사진을 선택해 주세요."),
                (.skin, "belly", "몸통을 촬영해 주세요.", "몸통이 잘 보이는 사진을 선택해 주세요."),
                (.skin, "foot", "발을 촬영해 주세요.", "발이 잘 보이는 사진을 선택해 주세요."),
            ]
            for (part, position, reason, expectedKey) in partGuidance {
                let error = NSError(domain: AISCErrorDomain, code: AISCErrorCode.frameRejected.rawValue,
                    userInfo: [AISCDisplayReasonKey: reason])
                let report = AIScanAlbumQualityReport(metadata: original, part: part)
                    .measured(nil, issue: "detect", error: error)
                XCTAssertEqual(AIScanCameraStrings.albumQualityFailureMessage(for: report, isInspecting: false,
                    analysisPosition: position, languageCode: language),
                    AIScanCameraStrings.localizedMessageKey(expectedKey, languageCode: language))
            }
        }
        XCTAssertNil(AIScanCameraStrings.albumQualityFailureMessage(for: AIScanAlbumQualityReport(metadata: original, part: .eye),
            isInspecting: true, analysisPosition: nil))
    }

    func testUntranslatedFailureReasonNeverLeaksToTheUser() {
        let error = NSError(domain: AISCErrorDomain, code: AISCErrorCode.frameRejected.rawValue,
            userInfo: [AISCDisplayReasonKey: "PRE_UNRECOGNIZED_INTERNAL_REASON"])
        let message = AIScanCameraStrings.albumDisplayMessage(for: error, partType: .eye, analysisPosition: nil, languageCode: "ko")
        XCTAssertEqual(message, "검사를 진행하지 못했어요. 다시 시도해 주세요.")
    }
}

@MainActor
private final class DeferredDismissalPhotoPicker: UIImagePickerController {
    private let host = UIViewController()
    private var afterDismissal: (() -> Void)?
    private(set) var dismissalRequested = false
    override var presentingViewController: UIViewController? { host }
    override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
        dismissalRequested = true
        afterDismissal = completion
    }
    func finishDismissal() {
        let completion = afterDismissal
        afterDismissal = nil
        completion?()
    }
}

private final class DeferredOriginalPhotoProvider: @unchecked Sendable {
    let provider = NSItemProvider()
    private let lock = NSLock()
    private var complete: ((URL?, Bool, Error?) -> Void)?
    var requested: Bool { lock.lock(); defer { lock.unlock() }; return complete != nil }
    init(preview: UIImage) {
        provider.previewImageHandler = { completion, _, _ in completion?(preview, nil) }
        provider.registerFileRepresentation(forTypeIdentifier: "public.jpeg", fileOptions: [], visibility: .all) { [weak self] completion in
            self?.lock.lock(); self?.complete = completion; self?.lock.unlock()
            return Progress(totalUnitCount: 100)
        }
    }
    func finish(url: URL?) {
        lock.lock(); let completion = complete; complete = nil; lock.unlock()
        completion?(url, false, url == nil ? NSError(domain: "fixture", code: 1) : nil)
    }
}
