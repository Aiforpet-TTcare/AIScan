# AIScan

### AI Health Diagnosis SDK for Dogs and Cats

[한국어](README.ko.md) · **English**

---

> **3.4.0** adds an optional [scan outcome](#optional-scan-outcome-340) callback.
> Existing integrations can keep their result handlers unchanged.
>
> **3.3.0** adds optional per-scan consent, photo-specific album
> positions, server-enabled upload identity, and longest-side subject sizing.
> Enable explicit consent only after the server rollout reaches your app.
>
> **3.2.5:** A host-supplied `guideUrl` is trusted: its links and redirects to
> other hosts are followed, and HTTP pages are allowed.
>
> **3.2.4:** The User Guide button opens the lightweight guide by default, and
> hosts can supply their own guide page with `guideUrl`.
>
> **3.2.3:** CocoaPods installations require iOS 15.0 or later so Xcode 27 can
> build them. Swift Package Manager still supports iOS 13.0.
>
> **3.2.2:** Multi-photo captures support a server-issued `groupId`. Disease
> analysis continues to use the server only. Projects
> must have server analysis enabled before upgrading. See [the migration guide](TTAPI_ONLY_MIGRATION.md).

**AIScan** is an AI-powered health diagnosis SDK for iOS that helps veterinarians and pet owners detect common health issues in dogs and cats through server-based image analysis. Camera and album quality checks remain on the device.

## Supported Diagnostics

| | Dog | Cat |
|---|:---:|:---:|
| **Eye** | ✅ | ✅ |
| **Teeth** | ✅ | ✅ |
| **Skin** (Ear / Body / Paws) | ✅ | - |

---

## Installation

### Swift Package Manager

Add the following to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/Aiforpet-TTcare/AIScan.git", exact: "3.4.1")
]
```

Or in Xcode: **File > Add Package Dependencies** and enter the repository URL.

### CocoaPods

CocoaPods remains a compatibility channel. New integrations should use Swift
Package Manager. Both installation paths must include the SDK's guide resources.

```ruby
pod 'AIScan',
    :git => 'https://github.com/Aiforpet-TTcare/AIScan.git',
    :tag => '3.4.1'
```

### Single public module

Swift Package Manager product:

```swift
.product(name: "AIScan", package: "AIScan")
```

Consumer code uses only `import AIScan`. The public Swift UI surface is available
through that facade; the Objective-C Core is neither a separate product nor
re-exported.
See [ARCHITECTURE.md](ARCHITECTURE.md), [migration guidance](SECURE_SPLIT_MIGRATION.md),
[CHANGELOG.md](CHANGELOG.md), and [RELEASE.md](RELEASE.md). Use a version only after
its release tag is published; examples on a release branch describe the candidate.

---

## Requirements

- iOS 13.0+ (Swift Package Manager), iOS 15.0+ (CocoaPods, from 3.2.3)
- Swift 5.9+
- Xcode 15+

---

## Authentication

AIScan authenticates with a **publishable key** that AI for Pet issues for your app.
Contact us to receive your key — we generate and provide it together with the app
registration (bundle ID) it is bound to.

| Key prefix | Use |
|---|---|
| `tt_pk_test_…` | Development / testing |
| `tt_pk_live_…` | Production |

Organization policy, including key-only contracted access, is resolved by the
server-side manifest and remains Core-owned.

> The publishable key is safe to ship in the app binary. It only mints
> short-lived access tokens at runtime; it cannot be used to read or modify
> account data.

---

## Setup

Configure the SDK once with the publishable key.

```swift
import AIScan

AIScanManager.configure(
    publishableKey: "tt_pk_test_xxxxxxxxxxxxxxxxxxxxxxxx"
)
```

The publishable key identifies the registered Test or Live app. The single-argument
configuration uses the production service. Existing integrations can explicitly
select the service environment with
`AIScanManager.configure(publishableKey: key, environment: .production)` or
`.development`; use the environment specified for your integration.

## Usage

### Camera scan

```swift
try AIScanManager.showCamera(
    petType: .dog,
    partType: .eye,
    on: self,
    petName: "Bori",
    petBreedName: "Maltese",
    enableResultView: true,
    enablePdfShare: true
) { result in
    switch result {
    case let .success(scan):
        if let partnerResult = scan.contractResult {
            // Pass the contracted payload to the host app without remapping.
            print(partnerResult)
        } else {
            print(scan.status)
        }
    case let .failure(error):
        print(error.localizedDescription)
    }
}
```

Hosts written against the 1.x/2.x `(String?, Error?)` completion can keep that
closure unchanged. `result` is the direct partner payload JSON when a scan
completes and `nil` otherwise — including a failed diagnosis, which the
original service answered with HTTP 500 and the gateway now returns as an
`ERROR` contract payload. `error` is always `nil`, exactly as in 1.x/2.x.
Retake is handled inside the camera and never reaches the host. Use the
`Result` completion above when the failure reason matters.

```swift
try AIScanManager.showCamera(petType: .dog, partType: .eye, on: self) { result, error in
    guard let result else {
        // Cancelled or failed; `error` is nil as in 1.x/2.x.
        return
    }
    deliver(resultJSON: result)
}
```

### Optional scan outcome (3.4.0)

Set `enableScanOutcome: true` for each scan and register `onScanOutcome`. The callback runs on the main actor once when the scan succeeds, the user cancels, or a final failure occurs. The SDK collects the events in order and returns them together. Omitting the flag or passing `false` keeps the previous behavior. Enabling it without registering a handler delivers no report. The original completion, single-result JSON and multi-photo array keep their existing formats.

In 3.4.1, an album inspection error that allows a retry adds `SCAN_RETRYABLE_ERROR` to the report. If the host dismisses the camera before the scan ends, the report includes `SCAN_CANCELLED`. Temporarily showing the album or a guide leaves the scan open.

```swift
import AIScan
import Foundation

try AIScanManager.showCamera(
    petType: .dog, partType: .eye, on: self,
    enableScanOutcome: true,
    onScanOutcome: { outcome in
        guard let data = try? JSONEncoder().encode(outcome) else { return }
        // Send data to your app's analytics queue.
    },
    completion: { result in
        // Keep your existing result handler.
    }
)
```

When using `makeCameraViewController`, pass the same flag and call
`AIScanManager.observeScanOutcome(on: camera) { outcome in /* collect */ }`
before presentation. It returns `false` for a disabled, unsupported or finished controller. Register one handler per launch and capture the host weakly. The callback receives `AIScanManager.ScanOutcome` (Codable). For example, a retry followed by a final failure encodes as follows.

```json
{
  "events": [
    {"eventName":"CAPTURE_COMPLETED","timestamp":1798502400000},
    {"eventName":"SCAN_RETRYABLE_ERROR","timestamp":1798502401000,"errorCode":"NETWORK_ERROR"},
    {"eventName":"SCAN_FAILED","timestamp":1798502407000}
  ],
  "error": {"code":"AUTH_ERROR"}
}
```

| Key | Type | Meaning |
| --- | --- | --- |
| `events` | Array | Events from this launch in occurrence order. Repeated attempts can produce repeated entries. |
| `events[].eventName` | String | One of the event names below. |
| `events[].timestamp` | Int64 | Device time at the event, in milliseconds since the Unix epoch. |
| `events[].errorCode` | String? | Reason for a retryable error. Omitted for other events. |
| `error` | Object or null | Final failure only. Null on success, partial success or cancellation. |
| `error.code` | String | Final failure reason. Uses the same code set as the retry reason. |

| Event | When recorded |
| --- | --- |
| `CAPTURE_COMPLETED` | Camera captured a photo or an album photo passed validation. |
| `ANALYSIS_STARTED` | The server accepted a photo for analysis. |
| `SCAN_RETRYABLE_ERROR` | An error allows another attempt in the same scan. |
| `CAPTURE_TIMEOUT` | The capture time limit was reached. |
| `QUALITY_REJECTED` | A photo must be retaken or selected again. |
| `SCAN_CANCELLED` | The user exited. This ends the scan without an error. |
| `SCAN_FAILED` | The scan ended with a final error. Read `error.code`. |

| Code | Meaning |
| --- | --- |
| `AUTH_ERROR` | Authentication or app identity validation failed. |
| `LIMIT_EXCEEDED` | Usage quota exhausted. |
| `RATE_LIMITED` | Too many requests (HTTP 429). |
| `NETWORK_ERROR` | Connection failed. |
| `REQUEST_TIMEOUT` | A request or analysis timed out. |
| `PERMISSION_DENIED` | Camera access was denied and the user closed the permission prompt. |
| `ANALYSIS_ERROR` | Upload or analysis failed, including a batch with no successful photos. |
| `UNKNOWN_ERROR` | Unclassified error. |

Use the existing completion to count successes and inspect each photo. An empty `error` alone does not imply success because cancellation also returns null. With the flag enabled, permission denial is final only when the prompt is closed, and nonrecoverable authentication or quota failures during album validation end the scan. Handle launch errors with `do/catch`. Force-quitting the app can prevent delivery. The report excludes images, identifiers, server responses and raw exception text.

This option controls delivery to your app. The SDK independently collects an installation identifier, scan interactions and performance data for service operation and analytics.

### Scan consent and original upload identity

Keep both consent options at `nil` until the server rollout enables them for
your app. Then pass the user's two choices independently. The SDK omits a
`nil` choice and sends an explicit `true` or `false` as a Boolean.

```swift
let camera = try AIScanManager.makeCameraViewController(
    petType: .dog,
    partType: .eye,
    petId: petID,
    userId: userID,
    trainingConsent: trainingChoice,
    hospitalViewConsent: hospitalViewChoice,
    allowsAlbum: true,
    enableMultiMode: true
) { result in
    handleScanResult(result)
}
```

The same options are available on `showCamera` and with either completion
style. Each selected photo uses the scan's consent choices for its upload and
analysis. Start a new scan after a user's choices change.

When the server enables original upload identity for your integration, supply
a non-blank `petId` and an optional `userId` in the format required by the
integration. Core keeps the supplied identifiers with each photo from upload
through analysis. If a prepared upload expires under this contract, select or
capture that photo again to start a new upload.

### Capture groups (3.2.2)

When `enableMultiMode` is enabled, the SDK gives each confirmed photo batch a
fresh capture UUID and sends it with the existing per-photo analysis requests.
The server assigns the `groupId`; the host app does not generate it or send an
additional group-registration request.

Read `groupId` from each object in `scan.jsonArray`. Objects from the same batch
carry the same server group ID when available. A later batch uses a new capture
UUID and receives a different group ID, even for the same pet on the same day.
For a single result, `scan.groupId` is optional. Group IDs may be absent in legacy
results or when no server group was received. Keep parsing these results as
before, and check each photo's status independently of its group membership.

The existing single-object callback, direct multi-result array, photo order and
`petId` remain unchanged. `groupId` identifies a capture batch; `petId` identifies
the animal across captures. Keep the same stable `petId` for that animal and
preserve unknown optional fields when forwarding callback JSON.

### Host-owned result view

```swift
let camera = try AIScanManager.makeCameraViewController(
    petType: .dog,
    partType: .eye,
    enableResultView: true,
    resultViewController: MyResultViewController()
)
present(camera, animated: true)
```

### Repeated scans

Call `showCamera(...)` or `makeCameraViewController(...)` for each new scan.
Present a fresh controller after the previous scan has closed; do not cache and
re-present a completed or cancelled controller. The SDK's in-flow retry action
starts another capture attempt without requiring a new controller.

A temporary full-screen presentation can pause the live camera. On return, the
SDK resumes an eligible camera flow without restarting a closed, completed,
cancelled, or diagnosing scan. Missing or unreadable guide animation resources
are skipped so they do not terminate the app or permanently block capture.

---

## Configuration Options

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `publishableKey` | `String` | *required* | Key issued for the host app. |
| `petType` | `PetType` | *required* | `.dog` or `.cat`. |
| `partType` | `PartType` | *required* | `.eye`, `.tooth`, `.skin`, `.ear`, `.belly`, or `.foot`. |
| `analysisSubpart` | `String?` | `nil` | Contract analysis subpart, when required. |
| `analysisPosition` | `String?` | `nil` | Contract analysis position, when required. |
| `userId` | `String?` | `nil` | Host app user identifier. |
| `petId` | `String?` | `nil` | Host app pet identifier. |
| `petName` | `String?` | `nil` | Name printed on the optional screening report. |
| `petBreedName` | `String?` | `nil` | Breed printed on the report cover. |
| `petBirthday` | `String?` | `nil` | Birthday printed on the report cover. |
| `petGender` | `String?` | `nil` | Gender printed on the report cover. |
| `recordId` | `String?` | `nil` | Host app record identifier. |
| `trainingConsent` | `Bool?` | `nil` | User's training consent choice. Set it after the server enables consent for your app. |
| `hospitalViewConsent` | `Bool?` | `nil` | User's hospital viewing consent choice. Set it after the server enables consent for your app. |
| `displayMetadata` | `[String: String]?` | `nil` | Display-safe metadata only. |
| `guideUrl` | `String?` | `nil` | HTTP(S) page opened by the User Guide button. The host app owns this page; its links and redirects are followed. When omitted or not a URL, the SDK's lightweight guide opens. |
| `enablesQuestionnaire` | `Bool` | `false` | Presents the SDK questionnaire when enabled. |
| `allowsAlbum` | `Bool` | `false` | Shows the photo-library entry when enabled. |
| `enableMultiMode` | `Bool` | `false` | Collects one to four photos for a single ordered-array JSON callback after closing the SDK camera. The host app displays the results. |
| `enableScanOutcome` | `Bool` | `false` | Enables the per-scan report for this launch. |
| `onScanOutcome` | `((AIScanManager.ScanOutcome) -> Void)?` | `nil` | Receives the ordered event list and optional terminal error once. |
| `enableResultView` | `Bool` | `false` | Presents the built-in result UI when explicitly enabled, independently of whether `contractResult` is also delivered. The default receives only the completion callback. |
| `enablePdfShare` | `Bool` | `true` | Shows the original result-footer action, generates the A4 report, then opens the system share sheet. |

### Privacy manifest

AIScan ships privacy manifests for both the public Swift UI resources and every
Core XCFramework slice. The SDK declares no tracking. For app functionality it
may transmit the selected/captured pet image, a host-supplied user identifier,
and host-supplied scan content such as pet, record, consent, and questionnaire
values.
Host apps remain responsible for matching their App Store privacy answers and
privacy notice to the identifiers and optional metadata they choose to provide.

`AIScanManager.onPDFExported` receives the protected local PDF URL on the main
actor before the share sheet opens. `AIScanManager.lastExportedPDFURL` retains
the most recently generated URL for the current process.

---

## Result Data

`AIScanResult` intentionally exposes only callback-safe fields.

| Field | Type | Description |
|---|---|---|
| `status` | `String` | Display status. |
| `diagnosisID` | `String?` | Server diagnosis identifier when available. |
| `groupId` | `String?` | Server-issued capture group, when available; optional for legacy results. |
| `symptoms` | `[AIScanSymptom]` | Display-safe symptom rows. |
| `contractResult` | `[String: Any]?` | Original partner payload dictionary, compatible with 3.0.9. |
| `typedContractResult` | `AIScanContractResult?` | Opt-in schema and payload view when schema metadata is available. |

`AIScanSymptom` carries display names, levels, labels, and optional image
URLs. It does not expose model names, raw prediction values, thresholds, or
network schema fields.

`contractResult` is always forwarded through the completion callback when the
server supplies one. Its presence does not control questionnaire presentation
or `enableResultView`; hosts that show partner JSON should do so with a separate
app-level option.

For partner results, `string`, `jsonString`, and `JSONEncoder` output the payload
directly. Server results without a contract payload retain the legacy
`petType`, `part`, `createdAt`, `response`, `userId`, `petId`, and `subPart`
fields where available. Server-only callbacks omit questionnaire answers. The
`questions` field in legacy on-device results belongs to that earlier flow.

If your 3.0.10/3.0.11 integration accesses `contractResult.schema` or
`contractResult.payload`, change those accesses to `typedContractResult`. The
`contractResult` property is a dictionary again in 3.0.12. See the
[3.0.12 upgrade notes](SECURE_SPLIT_MIGRATION.md#upgrading-from-309-3010-or-3011)
for typed construction and serialization details.

---

## Error Handling

The typed completion delivers terminal failures as `Error`. When handling a
Core error as `NSError`, read its domain and numeric code together. The
existing codes retain their meanings. When available, `userInfo["reason"]`,
HTTP status, and the localized failure reason and recovery suggestion provide
more detail. An expired prepared upload in an identity-enabled scan returns
`upload_ticket_expired` (405). Ask the user to select or capture the photo
again.

---

## Localization

The camera and album resources follow the host app's language. They include
English, Korean, Japanese, Italian, Swedish, and Thai.

---

## License

**Data and API Subscription License**

This library requires a subscription license to access the AIScan service.
Please refer to the service documentation for more details.

---

## Contact

For your publishable key or any other questions, visit [AI for Pet](https://www.aiforpet.com/).
## Multiple photos (3.1.0)

Pass `enableMultiMode: true` to `makeCameraViewController` or `showCamera` to
collect one to four photos. The argument is optional and defaults to `false`;
existing single-photo calls and callback JSON remain unchanged.

```swift
try AIScanManager.showCamera(
    petType: .dog, partType: .eye, on: self,
    allowsAlbum: true, enableMultiMode: true
) { result in
    switch result {
    case let .success(scan):
        for photo in scan.photoResults ?? [] {
            print(photo.photoIndex, photo.status)
            // photo.result contains this photo's unchanged callback payload.
            // photo.error or photo.reasonCode describes a failed/retake item.
        }
    case let .failure(error):
        print(error.localizedDescription) // cancellation or flow setup failure
    }
}
```

Preprocessing remains local.
After each photo passes, its original is uploaded while the review modal is open.
No analysis job starts before **View results** is pressed. Remove a photo before
confirmation to exclude it or close the camera to cancel the scan.

Legacy integrations automatically renew an expired upload before that photo's
first analysis job. When Intopet original upload identity is enabled, the user
must select or capture the photo again to start a new upload.

Confirmation starts all ready photos concurrently; a photo still uploading joins
when ready. Progress cycles through the selected photos. Matching questionnaires
are answered once and applied to their respective photo sessions. Completion
fires once after all selected photos finish and the SDK camera closes, including
failures in selection order. The host app displays the results. In multi mode,
`enableResultView`, `resultViewController`, and `enablePdfShare` are ignored;
these result-screen options apply only to single-photo scans.

The legacy string callback and `scan.string` return the same direct-result array as Android in multi mode:

```json
[
  {"status": "SUCCESS", "petType": "DOG", "part": "EYE", "subPart": "EYEL", "positionCode": "LEFT", "response": {"status": "NORMAL", "symptoms": []}},
  {"status": "RETRY", "reasonCode": "PRE_EYE_CBLUR_NOT_OK", "message": "Choose a clear photo."},
  {"status": "ERROR", "error": {"domain": "AIScan", "code": 1, "message": "Please try again.", "retryable": true}}
]
```

Each successful item is the original provider payload. The SDK does not add
`photoId`, `photoIndex` or a `result` wrapper to the JSON callback. Array order
matches photo selection order. Retake items use `status: RETRY` and retain their
reason/message; failed items use `status: ERROR` with error information.

The typed Swift completion still receives `AIScanResult`; use `jsonArray` for
the direct array or `photoResults` for typed entries with SDK photo IDs and
indexes starting at 1. `jsonObject` is for single-photo dictionaries. The typed
result's overall status is `SUCCESS` when every photo succeeds, `PARTIAL` when
some succeed, and `ERROR` when none succeed. A multi scan containing failed
photos still arrives through `.success`; inspect the per-photo statuses.
The optional structured metadata schema remains `ttcare.multi.v2`.

When upgrading from 3.1.3, parse each array item directly instead of reading its
`result` property. Previously stored wrapped arrays and aggregate objects remain
readable; serialization writes the direct-result array. Single-photo callbacks
are unchanged.

## Album image quality (3.1.5)

With `allowsAlbum: true`, the SDK checks the
selected image before starting analysis. It shows localized, actionable guidance
when a photo fails, including the required source resolution and color depth.
The analysis action stays disabled until the checks pass.

| Part | Minimum source width and height | Minimum source bits per pixel |
| --- | --- | --- |
| Skin | 1200 × 1200 px | 24 bpp |
| Eye | 900 × 900 px | 24 bpp |
| Teeth | 1400 × 1400 px | 24 bpp |

Each original album file must be at most **24 MiB (25,165,824 bytes)**. A larger
file is rejected before SDK image decoding, model inspection, or upload. The limit
applies per photo in both single- and multi-photo selection. Exactly 24 MiB is
accepted. Oversize selection keeps the album open so the user can choose another
photo.

JPEG, PNG and HEIC metadata are inspected before conversion. If source metadata
cannot be read, the SDK asks the user to select another photo. Detection sizes
refer to upright original pixels, before crop expansion or resizing. For eyes
and teeth, Core checks the detected region's longest side against the current
minimum and optional maximum. Both bounds are inclusive. This rule applies to
live capture and to single- and multi-photo album selection.
The default minimum is 270 px. The default maximum for teeth is 3000 px,
and an eye maximum applies when the server supplies one.

Each album eye or tooth photo keeps its own detected position when it is
uploaded and analyzed. An explicit `analysisSubpart` takes priority.

Before accepting an album photo, the SDK also runs the selected animal/body-part
classifier and the existing part-specific crop-blur model, using the configured
confidence thresholds. Eye/teeth blur inspection uses the detected subject crop;
dog skin uses the existing center-square blur input. A rejection, missing model
output, or inspection error keeps both single-photo analysis and automatic
multi-photo registration blocked. Localized guidance asks for a suitable, sharp
photo; inspection/service failures retain the existing retry handling.

The dog-skin model does not separately identify ear, belly, and foot. Those are
selected analysis positions; no new anatomical classifier is included. The full
original photo is preserved for server analysis. Passing the local checks does not
guarantee that the provider will return a successful diagnosis. The callback
format remains unchanged from 3.1.4.
