# AIScan

**한국어** · [English](README.md)

AIScan은 iOS에서 반려견의 눈·치아·피부와 반려묘의 눈·치아를 검사하는 SDK입니다.
검사 대상과 사진 품질은 기기에서 확인하고 분석은 서버에서 실행합니다.

## 설치

Swift Package Manager는
iOS 13 이상, CocoaPods는 iOS 15 이상을 지원합니다.

### Swift Package Manager

```swift
.package(url: "https://github.com/Aiforpet-TTcare/AIScan.git", exact: "3.4.1")
```

앱 대상에 `AIScan` 제품을 추가하세요.

### CocoaPods

```ruby
pod 'AIScan',
    :git => 'https://github.com/Aiforpet-TTcare/AIScan.git',
    :tag => '3.4.1'
```

## 앱에서 검사 시작

앱의 번들 ID로 발급된 공개 키를 사용합니다. 프로젝트에 서버 분석이 활성화되어
있어야 합니다. 앱에서는 `AIScan` 모듈을 가져와 키를 설정한 뒤 카메라를 여세요.

```swift
import AIScan

AIScanManager.configure(publishableKey: publishableKey)

try AIScanManager.showCamera(
    petType: .dog,
    partType: .eye,
    on: viewController,
    petId: petID,
    allowsAlbum: true
) { result in
    switch result {
    case let .success(scan):
        handleScanResult(scan)
    case let .failure(error):
        handleScanError(error)
    }
}
```

결과 화면과 문진은 기본적으로 꺼져 있습니다. 필요한 경우 카메라를 열 때
`enableResultView: true`와 `enablesQuestionnaire: true`를 지정하세요. 다중 사진
모드에서는 앱이 결과 화면을 표시합니다.

## 선택적 스캔 종료 보고서 (3.4.0)

검사를 시작할 때마다 `enableScanOutcome: true`와 `onScanOutcome`을 함께 지정하세요. 성공, 사용자 취소, 최종 실패 중 하나로 검사가 끝나면 메인 액터에서 콜백을 한 번 호출합니다. 검사 중 발생한 이벤트는 순서대로 모아 한 번에 전달합니다. 옵션을 생략하거나 `false`로 지정하면 기존 동작을 유지합니다. 옵션만 켜고 콜백을 등록하지 않으면 보고서를 받지 않습니다. 기존 완료 콜백과 단건 결과 JSON, 다중 사진 결과 배열 형식은 그대로입니다.

3.4.1부터 앨범 사진 검사 중 재시도 가능한 오류가 발생하면 보고서에 `SCAN_RETRYABLE_ERROR`가 추가됩니다. 검사가 끝나기 전에 호스트 앱이 카메라를 닫으면 `SCAN_CANCELLED`가 기록됩니다. 앨범이나 안내 화면을 잠시 열 때는 검사가 계속됩니다.

```swift
import AIScan
import Foundation

try AIScanManager.showCamera(
    petType: .dog, partType: .eye, on: viewController,
    enableScanOutcome: true,
    onScanOutcome: { outcome in
        guard let data = try? JSONEncoder().encode(outcome) else { return }
        // 앱에서 사용하는 통계 수집 대기열에 data를 전달합니다.
    },
    completion: { result in
        // 기존 결과 처리 코드를 유지합니다.
    }
)
```

`makeCameraViewController`를 사용할 때는 같은 옵션을 켜고 화면을 표시하기 전에
`AIScanManager.observeScanOutcome(on: camera) { outcome in /* 수집 */ }`으로 등록하세요.
옵션이 꺼졌거나 지원하지 않는 화면이거나 검사가 끝났으면 등록 함수가 `false`를 반환합니다. 검사마다 콜백 하나를 등록하고 앱 화면은 약한 참조로 캡처하세요. 콜백으로 받는 `AIScanManager.ScanOutcome`은 Codable을 지원합니다. 다음은 재시도 후 최종 실패한 예입니다.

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

| 키 | 자료형 | 의미 |
| --- | --- | --- |
| `events` | 배열 | 이번 검사에서 발생한 순서대로 담은 이벤트 목록입니다. 재시도하면 같은 이벤트가 여러 번 들어갈 수 있습니다. |
| `events[].eventName` | 문자열 | 아래 표의 이벤트명입니다. |
| `events[].timestamp` | Int64 | 기기에서 이벤트가 발생한 시각입니다. Unix 기준 밀리초 단위입니다. |
| `events[].errorCode` | 선택적 문자열 | 재시도 가능한 오류의 원인입니다. 다른 이벤트에서는 이 키를 생략합니다. |
| `error` | 객체 또는 null | 최종 실패 정보입니다. 성공, 부분 성공, 사용자 취소 시 null입니다. |
| `error.code` | 문자열 | 최종 실패 사유입니다. 재시도 오류와 같은 코드 목록을 사용합니다. |

| 이벤트 | 발생 시점 |
| --- | --- |
| `CAPTURE_COMPLETED` | 카메라 촬영 완료 또는 앨범 사진 검증 통과 |
| `ANALYSIS_STARTED` | 서버가 사진별 분석 요청을 접수함 |
| `SCAN_RETRYABLE_ERROR` | 같은 검사에서 다시 시도할 수 있는 오류가 발생함 |
| `CAPTURE_TIMEOUT` | 촬영 제한 시간 초과 |
| `QUALITY_REJECTED` | 사진을 다시 촬영하거나 선택해야 함 |
| `SCAN_CANCELLED` | 사용자가 검사를 닫음. 오류 없이 종료함 |
| `SCAN_FAILED` | 최종 실패로 종료함. `error.code`에서 사유 확인 가능 |

| 코드 | 의미 |
| --- | --- |
| `AUTH_ERROR` | 인증 또는 앱 식별 검증 실패 |
| `LIMIT_EXCEEDED` | 사용 한도 초과 |
| `RATE_LIMITED` | 요청 빈도 제한(HTTP 429) |
| `NETWORK_ERROR` | 네트워크 연결 실패 |
| `REQUEST_TIMEOUT` | 통신 또는 분석 요청 시간 초과 |
| `PERMISSION_DENIED` | 카메라 접근을 거부한 상태에서 권한 안내를 닫음 |
| `ANALYSIS_ERROR` | 업로드·분석 실패 또는 다중 사진 전체 실패 |
| `UNKNOWN_ERROR` | 분류되지 않은 오류 |

성공 여부와 사진별 결과는 기존 완료 콜백에서 확인하세요. 취소 시에도 `error`가 null이므로 성공으로 집계하지 않도록 주의하세요. 옵션을 켜면 권한 안내를 닫을 때 권한 거부를 확정하고, 앨범 검증 중 복구할 수 없는 인증·한도 오류가 발생하면 검사를 종료합니다. 검사 시작 전 오류는 `do/catch`로 처리합니다. 앱 강제 종료 시에는 전달을 보장하지 않습니다. 보고서에 사진, 식별자, 서버 응답, 오류 원문은 포함되지 않습니다.

이 옵션은 앱으로 보고서를 전달할지 결정합니다. SDK는 이 설정과 별개로 서비스 운영과 통계 분석을 위해 설치 식별자, 검사 중 상호작용, 성능 데이터를 수집합니다.

## 선택적 동의와 원본 업로드

서버 배포가 완료되어 해당 앱에서 동의 옵션을 사용할 수 있게 된 후에만
`trainingConsent`와 `hospitalViewConsent`를 전달하세요. 두 옵션은 독립적인
`Bool?`입니다. `nil`이면 해당 항목을 생략하고, `true`와 `false`는 사용자
선택대로 전달합니다.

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
)
```

`showCamera`와 `makeCameraViewController`의 두 콜백 형태에서 같은 옵션을
사용할 수 있습니다. 각 사진의 업로드와 분석에 해당 검사의 동의가 적용됩니다.
사용자 선택이 바뀌면 새 검사를 시작하세요.

서버에서 원본 업로드 식별자를 활성화한 연동은 비어 있지 않은 `petId`와
선택적 `userId`를 연동 규격에 맞춰 전달하세요. Core는 사진을 업로드할
때부터 분석할 때까지 같은 식별자를 사용합니다.

다중 사진 검사에서 기존 연동은 각 사진의 첫 분석 작업 전에 만료된
업로드를 자동으로 갱신합니다. Intopet 원본 업로드 식별자가 활성화된
연동에서 준비된 업로드가 만료되면 사용자가 사진을 다시 선택하거나
촬영해 새 업로드를 시작해야 합니다.

## 앨범 사진 검사

눈과 치아는 실시간 촬영과 단일·다중 앨범 검사에서 감지 영역의 긴 변을
허용 범위와 비교합니다. 크기는 자르거나 확대하기 전 원본 픽셀 기준이며,
최솟값과 설정된 최댓값을 포함합니다. 기본 최솟값은 270px, 치아의 기본
최댓값은 3000px입니다. 눈의 최댓값은 서버에서 지정한 경우 적용됩니다.
사진마다 감지된 눈·치아 위치가
유지되며, `analysisSubpart`를 지정하면 그 값이 우선합니다.

앨범 원본의 크기 제한은 사진당 24 MiB입니다. 원본 해상도와 색상 정보 요건은
[앨범 사진 검사 표](README.md#album-image-quality-315)에서 확인하세요.
앨범의 요구사항과 크기 안내는 한국어, 영어, 일본어, 이탈리아어, 스웨덴어,
태국어를 지원합니다.

## 콜백과 오류

서버 전용 콜백에는 문진 답변이 포함되지 않습니다. 서버가 연동 결과를
제공하면 `contractResult`로 받습니다. `enableMultiMode: true`에서는
선택 순서대로 사진별 성공과 실패를 받습니다. 기존 `(String?, Error?)`
콜백은 성공 시 JSON을 반환합니다. 실패 사유가 필요하면
`Result<AIScanResult, Error>` 콜백을 사용하세요.

Core 오류의 `NSError` 도메인과 코드를 함께 확인하세요. 실행 결과에 따라
`userInfo["reason"]`, HTTP 상태, 상세 원인과 해결 방법을 확인할 수 있습니다.
원본 업로드 식별자가 활성화된 검사에서 준비된 업로드가 만료되면
`upload_ticket_expired`(405)로 전달됩니다.

[변경 이력](CHANGELOG.md) · [전체 API 옵션과 결과 형식](README.md#configuration-options)
