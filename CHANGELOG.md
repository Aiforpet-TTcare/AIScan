# Changelog

## 3.4.1

- In 3.4.1, an album inspection error that allows a retry adds `SCAN_RETRYABLE_ERROR` to the report. If the host dismisses the camera before the scan ends, the report includes `SCAN_CANCELLED`. Temporarily showing the album or a guide leaves the scan open.
- 3.4.1부터 앨범 사진 검사 중 재시도 가능한 오류가 발생하면 보고서에 `SCAN_RETRYABLE_ERROR`가 추가됩니다. 검사가 끝나기 전에 호스트 앱이 카메라를 닫으면 `SCAN_CANCELLED`가 기록됩니다. 앨범이나 안내 화면을 잠시 열 때는 검사가 계속됩니다.

## 3.4.0

- Enable `enableScanOutcome` and register `onScanOutcome` to receive one ordered event list and an optional terminal error when a scan ends. Existing result callbacks and single- and multi-photo JSON formats are unchanged. The option defaults to off.
- `enableScanOutcome`을 켜고 `onScanOutcome`을 등록하면 스캔 종료 시 이벤트 목록과 최종 오류를 한 번 받습니다. 기본값은 꺼짐이며 기존 결과 콜백과 단건·다중 촬영 JSON 형식은 그대로 유지합니다.

## 3.3.0

### English

- Add independent optional `trainingConsent` and `hospitalViewConsent` to
  `AIScanManager` for single and multi-photo scans. The SDK preserves explicit
  Boolean values per photo. Leave both options at `nil` until the server
  rollout enables them for your app.
- `enableResultView` and `enablesQuestionnaire` continue to default to
  `false`. Set each to `true` to opt in. Server-only callbacks omit
  questionnaire answers.
- Keep each album eye or tooth photo's detected position through upload and
  analysis. An explicit `analysisSubpart` takes priority.
- For integrations with server-enabled original upload identity, carry the
  required `petId` and optional `userId` through each photo's upload and job.
  Ask the user to select or capture the photo again if its prepared upload
  expires.
- Check the detected region's longest side for eye and tooth photos against
  the server-provided size range. Live capture and album inspection use
  original pixels and inclusive limits. The album explains the requirement
  and size rejections in six languages.
- Add Core error reasons and recovery details to `NSError.userInfo` while
  retaining existing codes. The new prepared-upload expiry path uses code 405.

### 한국어

- 단일 및 다중 사진 검사에 선택적 `trainingConsent`와 `hospitalViewConsent`를
  추가했습니다. 각 사진에 사용자의 두 동의 값을 그대로 전달합니다.
  앱에서 서버 지원이 활성화될 때까지 두 옵션을 `nil`로 두세요.
- `enableResultView`와 `enablesQuestionnaire`의 기본값은 `false`입니다.
  사용할 항목을 각각 `true`로 설정하세요. 서버 전용 콜백에는 문진 답변이 포함되지 않습니다.
- 앨범의 눈·치아 사진마다 감지한 위치를 업로드와 분석에 전달합니다.
  명시적으로 지정한 `analysisSubpart`가 우선합니다.
- 원본 업로드 식별자가 서버에서 활성화된 연동은 각 사진의 업로드와 분석에
  필수 `petId`와 선택적 `userId`를 사용합니다. 준비된 업로드가 만료되면
  사진을 다시 선택하거나 촬영하세요.
- 눈·치아는 실시간 촬영과 앨범에서 원본 픽셀 기준 감지 영역의 긴 변을
  허용 범위와 비교합니다. 최솟값과 설정된 최댓값을 포함합니다. 앨범의 크기
  요구사항과 실패 안내는 여섯 언어를 지원합니다.
- 기존 Core 오류 코드를 유지하면서 `NSError.userInfo`에 오류 사유와 해결
  정보를 추가했습니다. 새 업로드 만료 경로는 코드 405를 사용합니다.

## 3.2.5 - 2026-11-12

- Trust a host-supplied `guideUrl`. Its links, redirects and pop-ups are followed even when they lead to another host, so a URL that redirects (for example to a `www.` host) no longer shows an empty guide screen.
- Accept HTTP as well as HTTPS for `guideUrl`. Loading plain HTTP still follows the host app's App Transport Security settings. Values that are not HTTP(S) URLs fall back to the SDK guide.
- The SDK's default lightweight guide keeps its restrictions: HTTPS only and navigation limited to `guide.ai4pet.com`.
- Core executable is byte-identical to 3.2.4. Only the Core framework version fields read by the SDK report 3.2.5. No migration is required.

## 3.2.4 - 2026-11-12

- Add an optional `guideUrl` argument to `showCamera` and `makeCameraViewController` (both completion styles) and to the public `AIScanCameraViewController` initializer. When it is a valid HTTPS URL, the User Guide button opens it instead of the SDK guide. Invalid or non-HTTPS values fall back to the SDK guide.
- Open the lightweight guide at `guide.ai4pet.com` by default. Korean, Japanese and Thai use their own pages; other languages use English.
- Keep guide navigation on the host of the URL that was opened. Other hosts, other ports, non-HTTPS schemes, redirects to other hosts and pop-ups to other hosts are not followed. Website data remains non-persistent.
- Render the guide screen in light appearance so guide text stays readable on devices and camera screens in dark appearance, and show a loading indicator until the page finishes loading.
- Do not present a guide screen for a URL the guide policy rejects.
- Core executable is byte-identical to 3.2.3. Only the Core framework version fields read by the SDK report 3.2.4. Callbacks, result JSON, capture and analysis behavior are unchanged.
- No migration is required. Existing calls compile unchanged.

## 3.2.3 - 2026-11-09

- Raise the CocoaPods deployment target from iOS 13.0 to iOS 15.0. Xcode 27 does not build pod targets below iOS 15.0, so 3.2.2 CocoaPods installations fail to build with the iOS 27 SDK.
- Swift Package Manager still supports iOS 13.0. Xcode raises the package target to its supported minimum.
- Swift sources, resources, callbacks and result JSON are unchanged from 3.2.2. The Core executable is byte-identical to 3.2.2. Only the Core framework version fields read by the SDK report 3.2.3.
- No host API or integration migration is required. CocoaPods hosts must use an iOS 15.0 or later deployment target.

## 3.2.2 - 2026-11-05

- Reject original album files larger than 24 MiB before image decoding, quality inspection, or upload. Exactly 24 MiB remains accepted, per photo, in single- and multi-photo modes on both picker paths.
- Keep the album open after an oversize selection and show localized recovery guidance directly below the photo selector in all six supported languages.
- Show the required source resolution for the selected part and clarify insufficient-color and unreadable-source messages.
- Match live eye/teeth blur guidance and album eye/teeth blur guidance to the rejection reason; keep sharpness guidance for the remaining focus failures.
- Preserve capture timing, original resolution/color thresholds, detected-size acceptance rules, callbacks, and capture grouping. No new detected-size upper bound is added.
- No host API or integration migration is required.

## 3.2.1

- Assign a fresh capture UUID to each confirmed multi-photo batch and send it
  through the existing per-photo analysis requests without an extra group API.
- Preserve the optional server-issued `groupId` in each direct callback array
  item and in rebuilt native results. Keep single callbacks, array order,
  existing payload fields and results without a group unchanged.
- Keep group membership when a confirmed batch has mixed successful and failed
  photos; each photo retains its own status. Do not add automatic reanalysis.
- Include the Core privacy manifest and the existing localized strings in the
  distributed framework and CocoaPods resource bundles.
- Align the Core framework version reported to the server with SDK 3.2.1.

## 3.2.0

- Disease analysis now runs exclusively through the server. Remove local disease
  inference, clinical post-processing, local heatmap generation and local-result
  record submission, including their diagnostic runtime.
- Keep camera/album classification, detection, blur and size checks on the device.
- Require explicit server-analysis authorization during preparation. Projects
  configured for local or mixed analysis must switch to server analysis before
  upgrading. Missing or unsupported routes fail before model downloads/uploads.
- Server errors no longer fall back to local disease analysis.
- Preserve public type names, historical route integers, result JSON, single/multi
  callback behavior, questionnaire display, result screens and PDF reports.
- Add localized project-configuration guidance in all six supported UI languages.



## 3.1.7

- Restore localized symptom names, explanations and result image URLs in the built-in single-photo result screen for native callback formats.
- Restore the complete analyzed catalog in PDF reports and distinguish unknown/unassessed findings from normal findings.
- Preserve native callback JSON and multi-photo collection, analysis and ordered array completion behavior.

## 3.1.6

- Multi-photo scans close the SDK camera before delivering their single ordered result-array callback. The host app owns the multi-photo result UI.
- In multi mode, ignore `enableResultView`, `resultViewController`, and `enablePdfShare`. Single-photo result screens and callback behavior are unchanged.

## 3.1.5

- Validate the selected animal and body part before accepting album photos. Eye/teeth detection alone no longer bypasses the animal classifier, and dog-skin photos also require content inspection.
- Apply existing pet/part crop-blur models and configured confidence thresholds to album inspection. Block single-photo analysis and automatic multi-photo registration on quality rejection or inspection failure, with localized guidance and existing retry recovery.
- Preserve source resolution, 24-bit color-depth and 270px eye/teeth longest-side requirements, upright original images for analysis, and the direct multi-result JSON array introduced in 3.1.4.
- Place photo-review scroll indicators in the outer margin while retaining photo sizes and 20pt content spacing.
- Correct two English teeth instructions and cover album classification/blur guidance across all six UI languages.

**Scope:** the existing dog-skin classifier does not distinguish ear/belly/foot. These remain user-selected positions. No new model or callback schema is introduced.

## 3.1.4

- Match Android multi-photo callbacks: each array item is the direct photo result, without an SDK-added photoId/photoIndex/result wrapper. Preserve provider fields, URLs and polygons.
- Keep failure and retake entries in selection order, using status/error/reasonCode/message directly on the array item. Return exactly one callback after every photo finishes.
- Retain typed Swift photoResults metadata and read previously stored wrapped arrays/aggregate objects. Single-photo callbacks remain unchanged.

**Multi-mode migration from 3.1.3:** read each array item directly instead of its result property. Array order identifies the selected photos.

## 3.1.3

- Deliver multi-photo callback JSON as the ordered root array; single-photo callbacks remain unchanged. Swift hosts can use `jsonArray` or typed `photoResults`.
- Display actual completed-photo count while rotating progress previews, so the counter does not cycle with the shown photo.
- Show inline activity and prevent conflicting album actions during loading and inspection, while keeping close available and ignoring late results.
- Start original-photo loading before dismissing its system picker, close the list immediately, and wait for dismissal before inspection or review. Show an available preview while loading and recover controls when loading or inspection times out.
- Move multi-photo review to a grid control beside the shutter, show it only after collecting a photo, and return every photo slot and back action directly to camera.
- Add validated album photos directly to multi-photo review; retain the explicit analysis button for single-photo album scans.
- Restore the album preview frame's screen-adaptive height while preserving centered fill cropping.
- Reduce the centered camera eye guide to two thirds of its previous size.

**Multi-mode migration:** parse the callback root as an array instead of reading
the former object's `results` property. The typed Swift completion still returns
`AIScanResult`; use `jsonArray` or `photoResults`. Multi mode remains opt-in and
defaults to `false`. Single-photo callbacks, Core binaries, quality criteria and
each photo's nested provider payload remain unchanged.

## 3.1.2

- Match album and multi-photo review to the dark camera style, with a pinned album action and separate camera/album controls.

- Expose the accepted-camera-photo callback to Objective-C Core so multi-photo captures open review instead of an invalid-input popup.
- Verify the actual optional-selector dispatch boundary and delivery of the accepted image to the UI.


## 3.1.1

- Fill the fixed diagnosis-progress photo frame with a centered crop for every image ratio.
- Apply terminal multi-photo progress immediately before returning the aggregate callback.


## 3.1.0

- Add optional `enableMultiMode` (default `false`) for one to four camera/album photos.
- Upload each accepted original during review; start TTAPI analyses concurrently only after confirmation.
- Return successes, retakes and failures together once in photo order, with unchanged nested result JSON and polygons.
- Add a themed photo review grid, rotating progress previews and an optional result summary with per-photo PDF export.
- Keep existing single-photo behavior and all six UI languages.


## 3.0.21

- Accept album eye and tooth detections when their longer side is at least
  270 original-image pixels. Reduce the tooth detection minimum from 400 to 270
  and stop requiring both detection dimensions to meet the minimum.
- Preserve source-image resolution/bit-depth checks, detection failures, original
  images for analysis, fixed center-cropped previews, Core binaries and callbacks.

## 3.0.20

- Preserve at least 16 points of horizontal padding on retake buttons in every
  UI language. Let longer translations expand the button instead of touching
  its rounded edges.

- Keep the album preview frame the same size when changing photos. Fill the frame
  using the photo’s display aspect ratio and center-crop overflow.
- Bound the frame to 380 points and adapt it to shorter viewports. Preserve the
  full original image for analysis and the border attached to the frame.
- Keep quality checks, user guidance, Core binaries and callback data unchanged.

## 3.0.19

- Keep the album border attached to the photo card itself so it resizes with the
  preview immediately when changing photos. Remove the separate shape path that
  could retain the preceding photo’s size.
- Preserve photo aspect-ratio sizing, maximum-height cropping, full originals for
  analysis, quality checks and Core binaries.

## 3.0.18

- Size the album preview from the selected photo’s display aspect ratio, including
  EXIF rotation. Landscape and square photos no longer share a fixed-height frame.
- Limit preview height to 380 points and 60% of the viewport on small screens.
  Crop overflow inside the preview; preserve the full original for analysis.
- Keep quality checks, localized guidance, Core binaries and callback data unchanged.

## 3.0.17

- Remove original-photo dimensions, detected-area dimensions and bit-depth values
  from the album screen. Retain the internal quality gates and measurements.
- Show only localized photo-checking status and actionable guidance, including
  the existing same-photo retry for service failures. Polygon callbacks and
  Core binaries are unchanged.

## 3.0.16

- Explain album photo failures in everyday language, with a clear next step,
  across all six UI languages. Show this guidance before the quality measurements.
- Keep internal error numbers and untranslated provider reasons out of user-facing
  messages. Diagnostic errors and callback data remain available to host code.
- Preserve photo-inspection service errors so connection problems do not ask users
  to replace a valid photo. Offer a retry with the same selected photo.
- Keep the existing quality thresholds, original measurements, Core binaries and
  polygon callback payloads unchanged.

### Validation

- 198 public SDK tests passed, covering actionable failures, body-part-specific guidance,
  service-error preservation, same-photo retry and all six localization packs.
- Installed CocoaPods consumer tests, all seven guide animations, iOS 13
  compatibility and public distribution audits passed.
- Core binaries are unchanged from the verified 3.0.15 release.

## 3.0.15

- Preserve the SDK verdict when a TTAPI diagnosis ends as failed. Native quality
  rejections now reach the retry flow instead of becoming AISC-202 server errors.
- Give album users photo-selection guidance for resolution, color depth, subject
  size, blur and missing subjects. Name eyes, teeth or skin explicitly and use
  selected-photo wording across all six UI languages. Separate service/model retry guidance from
  photo-quality rejections, including PREPROCESS model failures.
- Report invalid HTTP requests as AISC-400, preserving the HTTP status. Provide
  localized messages for network, timeout, configuration, authorization, upload
  and analysis failures in all six UI languages.
- Preserve native and partner polygons across dictionary, string and Codable
  result surfaces. Existing callback payloads without polygons stay unchanged.

### Validation

- 85 Core tests and 192 public tests passed, including native quality failures,
  all 58 reference error classifications and exact polygon JSON preservation.
- CocoaPods consumer tests passed, including runtime playback of all seven
  guides. Device-target iOS 13 compatibility and public artifact audits passed.
- Nine follow-up copy tests passed, and localization keys match across Korean,
  English, Japanese, Italian, Swedish and Thai.
- Live host acceptance with a polygon-enabled project and physical-device
  acceptance for this version remain outstanding.

## 3.0.14

- Inspect album file metadata before image conversion. Display source width,
  height and bits per pixel; show failures in red with readable reasons.
- Require at least 1200×1200 pixels for skin, 900×900 for eyes and 1400×1400
  for teeth, with at least 24 source bits per pixel. Unavailable source metadata
  is rejected instead of treating decoded BGRA storage as original color depth.
- Measure eye/teeth subjects in upright original pixels before resizing. Both
  axes must reach 270 pixels for eyes or 400 pixels for teeth. TTAPI performs
  this detection-only check before upload; provider diagnosis remains unchanged.
- Keep analysis disabled while checking, discard obsolete photo checks, and
  scroll the quality panel on small displays. Add English, Korean and Japanese
  quality messages. Camera capture thresholds and final callback formats remain
  unchanged.

- Support Apple's PNG header prefix when reading source bit depth. Match the
  existing thread-safe Core completion adapters so CocoaPods Swift 6 consumers
  compile the album inspection path.

### Validation

- 190 public tests and 81 Core tests passed. Swift 6 CocoaPods validation passed.
- Actual local dog/cat eye and teeth images and a dog belly image completed
  TTAPI analysis with the existing direct payload contract. Three low-resolution
  images were rejected before analysis. Ear/paw images passed the new source
  checks and the provider requested retakes through the existing SDK mechanism.
- iOS 13 device-target compatibility and public artifact audits passed.
- The same 12-image acceptance run completed on a physical iPhone 17 Pro
  running iOS 26.6.2: five TTAPI successes, two provider retakes and three
  original-quality rejections, with no application errors. Installed CocoaPods
  consumer tests passed, including playback of all seven guides.

## 3.0.13

### Fixes

- Decide the outcome of a server diagnosis from `sdk_result.status` alone. A
  failed diagnosis (`ERROR`) is now reported as a non-retryable failure with no
  result — the original service answered the same case with HTTP 500 — instead
  of a successful result carrying the partner error DTO. `RETRY` drives the
  in-camera retake regardless of the partner payload, and a missing required
  contract is no longer offered for retry. The partner payload is never
  interpreted by the SDK. Core rebuilt from the 3.0.13 source.

### Added

- Restore the original `(String?, Error?)` completion on `showCamera` and
  `makeCameraViewController` for hosts that branch only on a `nil` result, as
  1.x/2.x integrations do. `result` is the direct partner payload JSON
  (`AIScanResult.jsonString`) when a scan completes and `nil` when the flow ends
  without one — including a failed diagnosis, which the original service
  answered with HTTP 500 and the gateway now returns as an `ERROR` contract
  payload — and `error` is always `nil` exactly as 1.x/2.x delivered it;
  retake stays inside the camera. The `Result<AIScanResult, Error>` completion
  is unchanged and remains the way to observe the failure reason.

### Validation

- 173 public tests passed on the reference iPhone 17 Pro / iOS 26.2 simulator.
- Static and dynamic CocoaPods consumers passed installed-resource checks,
  playback of all seven guide animations, and legacy completion checks.
- iOS 13 device-target compatibility build, CocoaPods lint, and release-tree,
  resource, privacy, public-header, and distribution audits passed.
- Physical-device acceptance in customer host apps remains outstanding.

## 3.0.12

### Fixes

- Include all seven capture-guide animations in CocoaPods resource bundles and
  resolve packaged resources for both CocoaPods and Swift Package Manager.
- Skip missing or unreadable guide animations without terminating the app or
  leaving capture waiting indefinitely; complete a finite guide only once.
- Resume eligible live camera flows after temporary full-screen presentation,
  preserve the retry capture restart introduced in 3.0.10, and correct the initial
  popup position without repeating its entrance animation.
- Calculate the on-device questionnaire fallback against the remaining scan
  deadline after uploads, so slow uploads do not incorrectly extend the wait.
- Restore the 3.0.9 public environment configuration and partner result contract:
  dictionary access and direct payload JSON, including ordinary on-device result
  fields.

### Compatibility

`contractResult` is `[String: Any]?` again. Integrations that used the
`AIScanContractResult?` wrapper property in 3.0.10/3.0.11 must use
`typedContractResult` for schema/payload access. Structured construction accepts
a nonoptional `AIScanContractResult`; legacy dictionary and explicit `nil`
construction remain available. Partner JSON contains the direct payload, without
an SDK-added wrapper.

Create a fresh camera controller through the public factory for each new scan
after completion or cancellation. See the [migration guide](SECURE_SPLIT_MIGRATION.md)
for examples and host-app acceptance checks.

This patch corrects existing behavior; it does not introduce new network features
or change the partner payload schema. Host-app acceptance testing remains necessary
for integration-specific repeated-capture behavior.

### Validation

- 167 public simulator tests and 76 Core simulator tests passed.
- Static and dynamic CocoaPods consumers each passed installed-resource,
  actual guide-playback, and legacy result-contract checks.
- Device build, iOS 13 compatibility, resource, privacy, and distribution-boundary
  checks passed.
- Exact visual comparisons retain the original iOS 26.2 references and use separate
  verified iOS 18.5 references for system separator colors and the share symbol.
