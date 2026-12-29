#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreImage/CoreImage.h>
#import <AIScanCore/AISCConfiguration.h>
#import <AIScanCore/AISCDisplayResult.h>
#import <AIScanCore/AISCFrameEvaluation.h>
#import <AIScanCore/AISCScanTypes.h>
#import <AIScanCore/AISCSession.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^AISCCameraEngineCompletion)(NSError *_Nullable error);
typedef void (^AISCCameraPermissionCompletion)(BOOL granted);

@protocol AISCCameraEngineDelegate <NSObject>

- (void)cameraEngineDidUpdateFrameState:(AISCFrameEvaluation *)evaluation;
- (void)cameraEngineDidAcceptCaptureState:(AISCFrameEvaluation *)evaluation;
@optional
/// Display-only image accepted by the private on-device preprocess chain.
/// It contains no private diagnostic implementation metadata.
- (void)cameraEngineDidAcceptPreviewImage:(CIImage *)previewImage;
/// Requests source UI presentation using display-safe prompts only. Model and
/// network work may continue while the user answers.
- (void)cameraEngineDidCollectImageInput:(AISCImageInput *)input;
- (void)cameraEngineDidRequestQuestionnaire:(AISCQuestionnaire *)questionnaire;
@required
- (void)cameraEngineDidUpdateProgress:(double)normalizedProgress;
- (void)cameraEngineDidCompleteResult:(AISCDisplayResult *)result;
- (void)cameraEngineDidFail:(NSError *)error;

@end

/// Narrow UI-to-Core boundary. The binary owns AVCapture, scan transitions,
/// preprocess and diagnosis; source UI only renders approved events.
@protocol AISCCameraEngineControlling <NSObject>

@property (nonatomic, weak, nullable) id<AISCCameraEngineDelegate> delegate;
@property (nonatomic, assign) BOOL automaticallyCapturesReadyFrames;
@property (nonatomic, assign, readonly) AISCAnalysisMode analysisMode;
@property (nonatomic, strong, readonly) AVCaptureSession *captureSession;

- (void)prepareWithContext:(AISCScanContext *)context
                completion:(AISCCameraEngineCompletion)completion;
- (void)requestCameraAccess:(AISCCameraPermissionCompletion)completion NS_SWIFT_NAME(requestCameraAccess(completion:));
@optional
/// Creates an album input; uploadPhoto preserves that photo's detected eye/tooth position.
- (nullable AISCImageInput *)imageInputForPhotoImage:(CIImage *)image NS_SWIFT_NAME(photoInput(for:));
- (void)setPhotoCollectionEnabled:(BOOL)enabled NS_SWIFT_NAME(setPhotoCollectionEnabled(_:));
- (void)uploadPhotoInput:(AISCImageInput *)input
                progress:(nullable AISCDiagnosisProgress)progress
              completion:(AISCPhotoUploadCompletion)completion NS_SWIFT_NAME(uploadPhoto(_:progress:completion:));
- (void)diagnoseUploadedPhoto:(AISCUploadedPhoto *)photo NS_SWIFT_NAME(diagnoseUploadedPhoto(_:));
- (void)diagnoseUploadedPhoto:(AISCUploadedPhoto *)photo
            captureIdentifier:(nullable NSString *)captureIdentifier
                   photoIndex:(NSInteger)photoIndex
                   photoCount:(NSInteger)photoCount
    NS_SWIFT_NAME(diagnoseUploadedPhoto(_:captureIdentifier:photoIndex:photoCount:));
- (void)albumDidOpen NS_SWIFT_NAME(albumDidOpen());
- (void)albumDidCancel NS_SWIFT_NAME(albumDidCancel());
- (void)resultDidBecomeVisible NS_SWIFT_NAME(resultDidBecomeVisible());
- (void)resultDidShare NS_SWIFT_NAME(resultDidShare());
/// Multi-photo collection and batch milestones.
- (void)albumPhotoDidQueue NS_SWIFT_NAME(albumPhotoDidQueue());
/// Start the camera session before permission checks, without preparing or opening the camera.
- (void)sessionWillBeginWithContext:(AISCScanContext *)context NS_SWIFT_NAME(sessionWillBegin(context:));
/// Why the camera screen is closing without a result (close_button, swipe_dismiss, permission_close).
- (void)sessionWillEndWithReason:(NSString *)reason NS_SWIFT_NAME(sessionWillEnd(reason:));
- (void)photoBatchDidSubmitCount:(NSInteger)count NS_SWIFT_NAME(photoBatchDidSubmit(count:));
- (void)photoBatchDidCompleteCount:(NSInteger)count
                      successCount:(NSInteger)successCount
              diagnosisIdentifiers:(NSArray<NSString *> *)identifiers
    NS_SWIFT_NAME(photoBatchDidComplete(count:successCount:diagnosisIdentifiers:));
- (void)configurePhotoContext:(AISCScanContext *)context
                       photoID:(NSString *)photoID
                    photoIndex:(NSInteger)photoIndex
    NS_SWIFT_NAME(configurePhoto(_:photoID:photoIndex:));
@required
- (void)prepareWithContext:(AISCScanContext *)context
                  progress:(nullable AISCPreparationProgress)progress
                completion:(AISCCameraEngineCompletion)completion;
- (void)prepareWithContext:(AISCScanContext *)context
          detailedProgress:(nullable AISCPreparationDetailedProgress)progress
                completion:(AISCCameraEngineCompletion)completion;
- (BOOL)configureCameraForPosition:(AVCaptureDevicePosition)position
                         disable4K:(BOOL)disable4K
                             error:(NSError **)error NS_SWIFT_NAME(configure(position:disable4K:));
- (void)startRunning;
- (void)stopRunning;
- (BOOL)setTorchEnabled:(BOOL)enabled error:(NSError **)error NS_SWIFT_NAME(setTorchEnabled(_:));
- (BOOL)setZoomFactor:(CGFloat)factor error:(NSError **)error NS_SWIFT_NAME(setZoomFactor(_:));
- (BOOL)scaleZoomBy:(CGFloat)scale error:(NSError **)error NS_SWIFT_NAME(scaleZoom(by:));
- (void)requestCapture;
@optional
- (void)beginCaptureAttempt NS_SWIFT_NAME(beginCaptureAttempt());
- (void)captureAttemptStoppedByUser:(BOOL)user NS_SWIFT_NAME(captureAttemptStopped(byUser:));
- (void)captureAttemptTimedOut NS_SWIFT_NAME(captureAttemptTimedOut());
- (void)measurePhotoSubjectInImage:(CIImage *)image
                       completion:(AISCPhotoMeasurementCompletion)completion NS_SWIFT_NAME(measurePhotoSubject(in:completion:));
@required
/// Runs the album gate before uploading; a rejected photo is reported through the failure delegate and not uploaded.
- (void)diagnosePhotoImage:(CIImage *)image NS_SWIFT_NAME(diagnosePhoto(_:));
- (void)diagnosePhotoInput:(AISCImageInput *)input NS_SWIFT_NAME(diagnosePhoto(_:));
- (void)submitQuestionnaireAnswers:(NSArray<AISCQuestionnaireAnswer *> *)answers
    NS_SWIFT_NAME(submitQuestionnaireAnswers(_:));
- (void)resetCaptureAttempt NS_SWIFT_NAME(resetCaptureAttempt());
- (void)reset;
- (void)cancel;

@end

@interface AISCCameraEngine : NSObject <AISCCameraEngineControlling>

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithConfiguration:(AISCConfiguration *)configuration NS_DESIGNATED_INITIALIZER;

@end

NS_ASSUME_NONNULL_END
